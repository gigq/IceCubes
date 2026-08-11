import Foundation

public struct BlueskyOAuthClientMetadata: Codable, Equatable, Sendable {
  public var clientID: URL
  public var redirectURIs: [URL]
  public var scope: String

  public init(clientID: URL, redirectURIs: [URL], scope: String) {
    self.clientID = clientID
    self.redirectURIs = redirectURIs
    self.scope = scope
  }

  public static let gigq = Self(
    clientID: URL(string: "https://gigq.github.io/IceCubes/oauth-client-metadata.json")!,
    redirectURIs: [URL(string: "io.github.gigq:/oauth/callback")!],
    scope: "atproto transition:generic"
  )
}

public struct BlueskyOAuthSession: Codable, Equatable, Sendable {
  public let credentialReference: String
  public let did: String
  public var handle: String
  public let pdsURL: URL
  public let issuer: URL
  public var accessToken: String
  public var refreshToken: String
  public var tokenType: String
  public var scope: String
  public var expiresAt: Date
  public var authorizationServerDPoPNonce: String?
  public var resourceServerDPoPNonce: String?

  public init(
    credentialReference: String,
    did: String,
    handle: String,
    pdsURL: URL,
    issuer: URL,
    accessToken: String,
    refreshToken: String,
    tokenType: String,
    scope: String,
    expiresAt: Date,
    authorizationServerDPoPNonce: String? = nil,
    resourceServerDPoPNonce: String? = nil
  ) {
    self.credentialReference = credentialReference
    self.did = did
    self.handle = handle
    self.pdsURL = pdsURL
    self.issuer = issuer
    self.accessToken = accessToken
    self.refreshToken = refreshToken
    self.tokenType = tokenType
    self.scope = scope
    self.expiresAt = expiresAt
    self.authorizationServerDPoPNonce = authorizationServerDPoPNonce
    self.resourceServerDPoPNonce = resourceServerDPoPNonce
  }
}

public struct BlueskyPendingAuthorization: Codable, Equatable, Sendable {
  public let state: String
  public let codeVerifier: String
  public let handle: String
  public let did: String
  public let pdsURL: URL
  public let issuer: URL
  public let tokenEndpoint: URL
  public let redirectURI: URL
  public let keyReference: String
  public var dpopNonce: String?

  public init(
    state: String,
    codeVerifier: String,
    handle: String,
    did: String,
    pdsURL: URL,
    issuer: URL,
    tokenEndpoint: URL,
    redirectURI: URL,
    keyReference: String,
    dpopNonce: String? = nil
  ) {
    self.state = state
    self.codeVerifier = codeVerifier
    self.handle = handle
    self.did = did
    self.pdsURL = pdsURL
    self.issuer = issuer
    self.tokenEndpoint = tokenEndpoint
    self.redirectURI = redirectURI
    self.keyReference = keyReference
    self.dpopNonce = dpopNonce
  }
}

public struct BlueskyAuthorizationRequest: Equatable, Sendable {
  public let url: URL
  public let state: String

  public init(url: URL, state: String) {
    self.url = url
    self.state = state
  }
}

public protocol BlueskyCredentialStore: Sendable {
  func save(session: BlueskyOAuthSession) async throws
  func session(reference: String) async throws -> BlueskyOAuthSession?
  func deleteSession(reference: String) async throws

  func save(privateKey: Data, reference: String) async throws
  func privateKey(reference: String) async throws -> Data?
  func deletePrivateKey(reference: String) async throws

  func save(pendingAuthorization: BlueskyPendingAuthorization) async throws
  func pendingAuthorization(state: String) async throws -> BlueskyPendingAuthorization?
  func deletePendingAuthorization(state: String) async throws
}

public actor InMemoryBlueskyCredentialStore: BlueskyCredentialStore {
  private var sessions: [String: BlueskyOAuthSession] = [:]
  private var privateKeys: [String: Data] = [:]
  private var pendingAuthorizations: [String: BlueskyPendingAuthorization] = [:]

  public init() {}

  public func save(session: BlueskyOAuthSession) {
    sessions[session.credentialReference] = session
  }

  public func session(reference: String) -> BlueskyOAuthSession? {
    sessions[reference]
  }

  public func deleteSession(reference: String) {
    sessions[reference] = nil
  }

  public func save(privateKey: Data, reference: String) {
    privateKeys[reference] = privateKey
  }

  public func privateKey(reference: String) -> Data? {
    privateKeys[reference]
  }

  public func deletePrivateKey(reference: String) {
    privateKeys[reference] = nil
  }

  public func save(pendingAuthorization: BlueskyPendingAuthorization) {
    pendingAuthorizations[pendingAuthorization.state] = pendingAuthorization
  }

  public func pendingAuthorization(state: String) -> BlueskyPendingAuthorization? {
    pendingAuthorizations[state]
  }

  public func deletePendingAuthorization(state: String) {
    pendingAuthorizations[state] = nil
  }
}

public enum BlueskyOAuthError: Error, Equatable, Sendable {
  case invalidHandle
  case invalidDIDDocument
  case missingPDS
  case missingAuthorizationServer
  case unsupportedAuthorizationServer
  case invalidCallback
  case stateMismatch
  case issuerMismatch
  case missingPendingAuthorization
  case missingPrivateKey
  case invalidTokenResponse
  case missingDPoPNonce
  case subjectMismatch
  case revokedSession
  case invalidHTTPResponse(statusCode: Int, body: String)
}
