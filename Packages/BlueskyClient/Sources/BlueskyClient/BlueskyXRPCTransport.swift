import Foundation
#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

public enum BlueskyXRPCError: Error, Equatable, Sendable {
  case missingSession
  case missingPrivateKey
  case invalidCursor
  case invalidResponse
  case missingDPoPNonce
  case requestFailed(statusCode: Int, error: String?, message: String?)
  case unsupportedFeature
}

public actor BlueskyXRPCTransport {
  public typealias ResponseProvider = @Sendable (URLRequest) async throws -> (Data, URLResponse)

  private let credentialReference: String
  private let store: any BlueskyCredentialStore
  private let oauthService: BlueskyOAuthService
  private let responseProvider: ResponseProvider
  private let decoder: JSONDecoder
  private let encoder: JSONEncoder

  public init(
    credentialReference: String,
    store: any BlueskyCredentialStore,
    oauthService: BlueskyOAuthService,
    responseProvider: @escaping ResponseProvider = { request in
      try await URLSession.shared.data(for: request)
    }
  ) {
    self.credentialReference = credentialReference
    self.store = store
    self.oauthService = oauthService
    self.responseProvider = responseProvider
    decoder = JSONDecoder()
    encoder = JSONEncoder()
  }

  public func get<Response: Decodable & Sendable>(
    _ nsid: String,
    query: [URLQueryItem] = [],
    as type: Response.Type = Response.self
  ) async throws -> Response {
    try await send(method: "GET", nsid: nsid, query: query, body: nil, contentType: nil)
  }

  public func post<Body: Encodable & Sendable, Response: Decodable & Sendable>(
    _ nsid: String,
    body: Body,
    as type: Response.Type = Response.self
  ) async throws -> Response {
    try await send(
      method: "POST",
      nsid: nsid,
      query: [],
      body: try encoder.encode(body),
      contentType: "application/json"
    )
  }

  public func postWithoutResponse<Body: Encodable & Sendable>(
    _ nsid: String,
    body: Body
  ) async throws {
    let _: EmptyResponse = try await post(nsid, body: body)
  }

  public func upload<Response: Decodable & Sendable>(
    _ nsid: String,
    data: Data,
    mimeType: String,
    as type: Response.Type = Response.self
  ) async throws -> Response {
    try await send(
      method: "POST",
      nsid: nsid,
      query: [],
      body: data,
      contentType: mimeType
    )
  }

  private func send<Response: Decodable & Sendable>(
    method: String,
    nsid: String,
    query: [URLQueryItem],
    body: Data?,
    contentType: String?
  ) async throws -> Response {
    var session = try await validSession()
    guard let keyData = try await store.privateKey(reference: credentialReference) else {
      throw BlueskyXRPCError.missingPrivateKey
    }
    let key = try DPoPKey(rawRepresentation: keyData)

    for attempt in 0..<3 {
      let endpoint = session.pdsURL.appending(path: "xrpc/\(nsid)")
      var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
      if !query.isEmpty { components?.queryItems = query }
      guard let url = components?.url else { throw BlueskyXRPCError.invalidResponse }

      var request = URLRequest(url: url)
      request.httpMethod = method
      request.httpBody = body
      request.setValue("application/json", forHTTPHeaderField: "Accept")
      if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
      if let proxy = proxyService(for: nsid) {
        request.setValue(proxy, forHTTPHeaderField: "atproto-proxy")
      }
      request.setValue("DPoP \(session.accessToken)", forHTTPHeaderField: "Authorization")
      request.setValue(
        try key.proof(
          method: method,
          url: url,
          nonce: session.resourceServerDPoPNonce,
          accessToken: session.accessToken
        ),
        forHTTPHeaderField: "DPoP"
      )

      let (data, response) = try await responseProvider(request)
      guard let http = response as? HTTPURLResponse else {
        throw BlueskyXRPCError.invalidResponse
      }
      guard let nonce = http.value(forHTTPHeaderField: "DPoP-Nonce") else {
        throw BlueskyXRPCError.missingDPoPNonce
      }
      if nonce != session.resourceServerDPoPNonce {
        session.resourceServerDPoPNonce = nonce
        try await store.save(session: session)
        if !(200..<300).contains(http.statusCode), attempt < 2 { continue }
      }
      if http.statusCode == 401, attempt < 2 {
        session = try await oauthService.refresh(reference: credentialReference)
        continue
      }
      guard (200..<300).contains(http.statusCode) else {
        let body = try? decoder.decode(XRPCErrorBody.self, from: data)
        throw BlueskyXRPCError.requestFailed(
          statusCode: http.statusCode,
          error: body?.error,
          message: body?.message
        )
      }
      if Response.self == EmptyResponse.self, data.isEmpty {
        return EmptyResponse() as! Response
      }
      return try decoder.decode(Response.self, from: data)
    }
    throw BlueskyXRPCError.invalidResponse
  }

  private func validSession() async throws -> BlueskyOAuthSession {
    guard let session = try await store.session(reference: credentialReference) else {
      throw BlueskyXRPCError.missingSession
    }
    if session.expiresAt.timeIntervalSinceNow < 30 {
      return try await oauthService.refresh(reference: credentialReference)
    }
    return session
  }

  private func proxyService(for nsid: String) -> String? {
    if nsid.hasPrefix("app.bsky.") {
      return "did:web:api.bsky.app#bsky_appview"
    }
    if nsid == "com.atproto.moderation.createReport" {
      return "did:plc:ar7c4by46qjdydhdevvrndac#atproto_labeler"
    }
    return nil
  }
}

private struct XRPCErrorBody: Decodable {
  let error: String?
  let message: String?
}

private struct EmptyResponse: Codable, Sendable {
  init() {}
}
