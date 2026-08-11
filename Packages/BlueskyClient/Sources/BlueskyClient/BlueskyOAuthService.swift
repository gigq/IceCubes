import CryptoKit
import Foundation
#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

public actor BlueskyOAuthService {
  public typealias ResponseProvider = @Sendable (URLRequest) async throws -> (Data, URLResponse)

  private let metadata: BlueskyOAuthClientMetadata
  private let store: any BlueskyCredentialStore
  private let responseProvider: ResponseProvider
  private let decoder: JSONDecoder

  public init(
    metadata: BlueskyOAuthClientMetadata = .gigq,
    store: any BlueskyCredentialStore,
    responseProvider: @escaping ResponseProvider = { request in
      try await URLSession.shared.data(for: request)
    }
  ) {
    self.metadata = metadata
    self.store = store
    self.responseProvider = responseProvider
    decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
  }

  public func prepareAuthorization(handle input: String) async throws -> BlueskyAuthorizationRequest {
    let handle = normalizedHandle(input)
    guard !handle.isEmpty else { throw BlueskyOAuthError.invalidHandle }
    let did = try await resolveDID(for: handle)
    let pdsURL = try await resolvePDS(for: did)
    let protectedResource: ProtectedResourceMetadata = try await get(
      pdsURL.appending(path: ".well-known/oauth-protected-resource")
    )
    guard let issuer = protectedResource.authorizationServers.first else {
      throw BlueskyOAuthError.missingAuthorizationServer
    }
    let server: AuthorizationServerMetadata = try await get(
      issuer.appending(path: ".well-known/oauth-authorization-server")
    )
    guard server.issuer == issuer,
      server.dpopSigningAlgValuesSupported.contains("ES256"),
      server.codeChallengeMethodsSupported.contains("S256"),
      server.clientIdMetadataDocumentSupported,
      server.requireRequestURIRegistration != false
    else {
      throw BlueskyOAuthError.unsupportedAuthorizationServer
    }

    let state = randomURLSafeString(byteCount: 32)
    let codeVerifier = randomURLSafeString(byteCount: 64)
    let codeChallenge = Base64URL.encode(Data(SHA256.hash(data: Data(codeVerifier.utf8))))
    let key = DPoPKey()
    let keyReference = "bluesky.dpop.pending.\(state)"
    let redirectURI = metadata.redirectURIs[0]

    var pending = BlueskyPendingAuthorization(
      state: state,
      codeVerifier: codeVerifier,
      handle: handle,
      did: did,
      pdsURL: pdsURL,
      issuer: issuer,
      tokenEndpoint: server.tokenEndpoint,
      redirectURI: redirectURI,
      keyReference: keyReference
    )
    try await store.save(privateKey: key.rawRepresentation, reference: keyReference)

    let parameters = [
      "client_id": metadata.clientID.absoluteString,
      "code_challenge": codeChallenge,
      "code_challenge_method": "S256",
      "dpop_jkt": key.thumbprint,
      "login_hint": handle,
      "redirect_uri": redirectURI.absoluteString,
      "response_type": "code",
      "scope": metadata.scope,
      "state": state,
    ]
    let par: PushedAuthorizationResponse = try await dpopFormRequest(
      url: server.pushedAuthorizationRequestEndpoint,
      parameters: parameters,
      key: key,
      nonce: &pending.dpopNonce
    )
    try await store.save(pendingAuthorization: pending)

    var authorizationComponents = URLComponents(
      url: server.authorizationEndpoint,
      resolvingAgainstBaseURL: false
    )
    authorizationComponents?.queryItems = [
      URLQueryItem(name: "client_id", value: metadata.clientID.absoluteString),
      URLQueryItem(name: "request_uri", value: par.requestURI),
    ]
    guard let authorizationURL = authorizationComponents?.url else {
      throw BlueskyOAuthError.unsupportedAuthorizationServer
    }
    return BlueskyAuthorizationRequest(url: authorizationURL, state: state)
  }

  public func completeAuthorization(callbackURL: URL) async throws -> BlueskyOAuthSession {
    guard let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
      let code = components.queryValue(named: "code"),
      let state = components.queryValue(named: "state")
    else {
      throw BlueskyOAuthError.invalidCallback
    }
    guard var pending = try await store.pendingAuthorization(state: state) else {
      throw BlueskyOAuthError.missingPendingAuthorization
    }
    guard pending.state == state else { throw BlueskyOAuthError.stateMismatch }
    if let callbackIssuer = components.queryValue(named: "iss"),
      callbackIssuer != pending.issuer.absoluteString
    {
      throw BlueskyOAuthError.issuerMismatch
    }
    guard let keyData = try await store.privateKey(reference: pending.keyReference) else {
      throw BlueskyOAuthError.missingPrivateKey
    }
    let key = try DPoPKey(rawRepresentation: keyData)
    let token: TokenResponse = try await dpopFormRequest(
      url: pending.tokenEndpoint,
      parameters: [
        "client_id": metadata.clientID.absoluteString,
        "code": code,
        "code_verifier": pending.codeVerifier,
        "grant_type": "authorization_code",
        "redirect_uri": pending.redirectURI.absoluteString,
      ],
      key: key,
      nonce: &pending.dpopNonce
    )
    guard token.tokenType.caseInsensitiveCompare("DPoP") == .orderedSame,
      let refreshToken = token.refreshToken
    else {
      throw BlueskyOAuthError.invalidTokenResponse
    }
    if let subject = token.sub, subject != pending.did {
      throw BlueskyOAuthError.subjectMismatch
    }

    let credentialReference = pending.did
    let session = BlueskyOAuthSession(
      credentialReference: credentialReference,
      did: pending.did,
      handle: pending.handle,
      pdsURL: pending.pdsURL,
      issuer: pending.issuer,
      accessToken: token.accessToken,
      refreshToken: refreshToken,
      tokenType: token.tokenType,
      scope: token.scope ?? metadata.scope,
      expiresAt: .now.addingTimeInterval(TimeInterval(token.expiresIn)),
      authorizationServerDPoPNonce: pending.dpopNonce
    )
    try await store.save(privateKey: keyData, reference: credentialReference)
    try await store.save(session: session)
    try await store.deletePrivateKey(reference: pending.keyReference)
    try await store.deletePendingAuthorization(state: state)
    return session
  }

  public func refresh(reference: String) async throws -> BlueskyOAuthSession {
    guard var session = try await store.session(reference: reference) else {
      throw BlueskyOAuthError.revokedSession
    }
    guard let keyData = try await store.privateKey(reference: reference) else {
      throw BlueskyOAuthError.missingPrivateKey
    }
    let key = try DPoPKey(rawRepresentation: keyData)
    let metadata: AuthorizationServerMetadata = try await get(
      session.issuer.appending(path: ".well-known/oauth-authorization-server")
    )
    let token: TokenResponse = try await dpopFormRequest(
      url: metadata.tokenEndpoint,
      parameters: [
        "client_id": self.metadata.clientID.absoluteString,
        "grant_type": "refresh_token",
        "refresh_token": session.refreshToken,
      ],
      key: key,
      nonce: &session.authorizationServerDPoPNonce
    )
    guard token.tokenType.caseInsensitiveCompare("DPoP") == .orderedSame else {
      throw BlueskyOAuthError.invalidTokenResponse
    }
    if let subject = token.sub, subject != session.did {
      throw BlueskyOAuthError.subjectMismatch
    }
    session.accessToken = token.accessToken
    session.refreshToken = token.refreshToken ?? session.refreshToken
    session.tokenType = token.tokenType
    session.scope = token.scope ?? session.scope
    session.expiresAt = .now.addingTimeInterval(TimeInterval(token.expiresIn))
    try await store.save(session: session)
    return session
  }

  private func normalizedHandle(_ input: String) -> String {
    let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
    return String(value.hasPrefix("@") ? value.dropFirst() : value[...]).lowercased()
  }

  private func resolveDID(for handle: String) async throws -> String {
    if handle.hasPrefix("did:") { return handle }
    guard let wellKnownURL = URL(string: "https://\(handle)/.well-known/atproto-did") else {
      throw BlueskyOAuthError.invalidHandle
    }
    do {
      var request = URLRequest(url: wellKnownURL)
      request.setValue("text/plain", forHTTPHeaderField: "Accept")
      let (data, response) = try await responseProvider(request)
      try validate(response: response, data: data)
      let did = String(decoding: data, as: UTF8.self)
        .trimmingCharacters(in: .whitespacesAndNewlines)
      if did.hasPrefix("did:") { return did }
    } catch {
      // DNS-only handles are resolved through the public AppView helper below.
    }

    var components = URLComponents(
      string: "https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle"
    )!
    components.queryItems = [URLQueryItem(name: "handle", value: handle)]
    guard let helperURL = components.url else { throw BlueskyOAuthError.invalidHandle }
    let resolution: HandleResolution = try await get(helperURL)
    guard resolution.did.hasPrefix("did:") else { throw BlueskyOAuthError.invalidHandle }
    return resolution.did
  }

  private func resolvePDS(for did: String) async throws -> URL {
    let documentURL: URL
    if did.hasPrefix("did:plc:") {
      documentURL = URL(string: "https://plc.directory/\(did)")!
    } else if did.hasPrefix("did:web:") {
      let host = String(did.dropFirst("did:web:".count)).replacingOccurrences(of: ":", with: "/")
      documentURL = URL(string: "https://\(host)/.well-known/did.json")!
    } else {
      throw BlueskyOAuthError.invalidDIDDocument
    }
    let document: DIDDocument = try await get(documentURL)
    guard document.id == did else { throw BlueskyOAuthError.invalidDIDDocument }
    guard let service = document.service.first(where: { $0.type == "AtprotoPersonalDataServer" })
    else {
      throw BlueskyOAuthError.missingPDS
    }
    return service.serviceEndpoint
  }

  private func get<Value: Decodable>(_ url: URL) async throws -> Value {
    var request = URLRequest(url: url)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    let (data, response) = try await responseProvider(request)
    try validate(response: response, data: data)
    return try decoder.decode(Value.self, from: data)
  }

  private func dpopFormRequest<Value: Decodable>(
    url: URL,
    parameters: [String: String],
    key: DPoPKey,
    nonce: inout String?
  ) async throws -> Value {
    for attempt in 0..<2 {
      var request = URLRequest(url: url)
      request.httpMethod = "POST"
      request.httpBody = parameters.formURLEncodedData
      request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
      request.setValue(
        try key.proof(method: "POST", url: url, nonce: nonce),
        forHTTPHeaderField: "DPoP"
      )
      let (data, response) = try await responseProvider(request)
      guard let http = response as? HTTPURLResponse,
        let returnedNonce = http.value(forHTTPHeaderField: "DPoP-Nonce")
      else { throw BlueskyOAuthError.missingDPoPNonce }
      if !(200..<300).contains(http.statusCode), attempt == 0 {
        nonce = returnedNonce
        continue
      }
      try validate(response: response, data: data)
      nonce = returnedNonce
      return try decoder.decode(Value.self, from: data)
    }
    throw BlueskyOAuthError.invalidTokenResponse
  }

  private func validate(response: URLResponse, data: Data) throws {
    guard let http = response as? HTTPURLResponse else {
      throw BlueskyOAuthError.invalidHTTPResponse(statusCode: -1, body: "Non-HTTP response")
    }
    guard (200..<300).contains(http.statusCode) else {
      throw BlueskyOAuthError.invalidHTTPResponse(
        statusCode: http.statusCode,
        body: String(decoding: data.prefix(2_048), as: UTF8.self)
      )
    }
  }

  private func randomURLSafeString(byteCount: Int) -> String {
    var generator = SystemRandomNumberGenerator()
    let bytes = (0..<byteCount).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
    return Base64URL.encode(Data(bytes))
  }
}

private struct ProtectedResourceMetadata: Decodable {
  let authorizationServers: [URL]
}

private struct HandleResolution: Decodable {
  let did: String
}

private struct AuthorizationServerMetadata: Decodable {
  let issuer: URL
  let authorizationEndpoint: URL
  let tokenEndpoint: URL
  let pushedAuthorizationRequestEndpoint: URL
  let dpopSigningAlgValuesSupported: [String]
  let codeChallengeMethodsSupported: [String]
  let clientIdMetadataDocumentSupported: Bool
  let requireRequestURIRegistration: Bool?
}

private struct PushedAuthorizationResponse: Decodable {
  let requestURI: String
  let expiresIn: Int
}

private struct TokenResponse: Decodable {
  let accessToken: String
  let refreshToken: String?
  let tokenType: String
  let scope: String?
  let expiresIn: Int
  let sub: String?
}

private struct DIDDocument: Decodable {
  let id: String
  let service: [Service]

  struct Service: Decodable {
    let id: String
    let type: String
    let serviceEndpoint: URL
  }
}

private extension URLComponents {
  func queryValue(named name: String) -> String? {
    queryItems?.first { $0.name == name }?.value
  }
}

private extension Dictionary where Key == String, Value == String {
  var formURLEncodedData: Data {
    var components = URLComponents()
    components.queryItems = sorted { $0.key < $1.key }.map {
      URLQueryItem(name: $0.key, value: $0.value)
    }
    return Data((components.percentEncodedQuery ?? "").utf8)
  }
}
