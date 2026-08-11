import BlueskyClient
import Env
import Foundation
import KeychainSwift

public actor KeychainBlueskyCredentialStore: BlueskyCredentialStore {
  public static let shared = KeychainBlueskyCredentialStore()

  public init() {}

  public func save(session: BlueskyOAuthSession) throws {
    try set(session, key: sessionKey(session.credentialReference))
  }

  public func session(reference: String) throws -> BlueskyOAuthSession? {
    try get(BlueskyOAuthSession.self, key: sessionKey(reference))
  }

  public func deleteSession(reference: String) {
    keychain.delete(sessionKey(reference))
  }

  public func save(privateKey: Data, reference: String) {
    keychain.set(privateKey, forKey: privateKeyKey(reference), withAccess: .accessibleAfterFirstUnlockThisDeviceOnly)
  }

  public func privateKey(reference: String) -> Data? {
    keychain.getData(privateKeyKey(reference))
  }

  public func deletePrivateKey(reference: String) {
    keychain.delete(privateKeyKey(reference))
  }

  public func save(pendingAuthorization: BlueskyPendingAuthorization) throws {
    try set(pendingAuthorization, key: pendingKey(pendingAuthorization.state))
  }

  public func pendingAuthorization(state: String) throws -> BlueskyPendingAuthorization? {
    try get(BlueskyPendingAuthorization.self, key: pendingKey(state))
  }

  public func deletePendingAuthorization(state: String) {
    keychain.delete(pendingKey(state))
  }

  private var keychain: KeychainSwift {
    let keychain = KeychainSwift()
    #if !DEBUG && !targetEnvironment(simulator)
      keychain.accessGroup = AppInfo.keychainGroup
    #endif
    return keychain
  }

  private func set<Value: Encodable>(_ value: Value, key: String) throws {
    let data = try JSONEncoder().encode(value)
    guard keychain.set(
      data,
      forKey: key,
      withAccess: .accessibleAfterFirstUnlockThisDeviceOnly
    ) else {
      throw CredentialStoreError.writeFailed
    }
  }

  private func get<Value: Decodable>(_ type: Value.Type, key: String) throws -> Value? {
    guard let data = keychain.getData(key) else { return nil }
    return try JSONDecoder().decode(type, from: data)
  }

  private func sessionKey(_ reference: String) -> String { "bluesky.oauth.session.\(reference)" }
  private func privateKeyKey(_ reference: String) -> String { "bluesky.oauth.dpop.\(reference)" }
  private func pendingKey(_ state: String) -> String { "bluesky.oauth.pending.\(state)" }
}

private enum CredentialStoreError: Error {
  case writeFailed
}

