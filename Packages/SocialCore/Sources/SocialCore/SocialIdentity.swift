import Foundation

public enum SocialNetwork: String, Codable, CaseIterable, Hashable, Sendable {
  case mastodon
  case bluesky
}

public struct SocialAccountID: Codable, Hashable, Sendable, Identifiable {
  public let network: SocialNetwork
  public let rawValue: String

  public var id: String { "\(network.rawValue):\(rawValue)" }

  public init(network: SocialNetwork, rawValue: String) {
    self.network = network
    self.rawValue = rawValue
  }
}

public struct SocialPostID: Codable, Hashable, Sendable, Identifiable {
  public let network: SocialNetwork
  public let rawValue: String

  public var id: String { "\(network.rawValue):\(rawValue)" }

  public init(network: SocialNetwork, rawValue: String) {
    self.network = network
    self.rawValue = rawValue
  }
}

public struct SocialProfileID: Codable, Hashable, Sendable, Identifiable {
  public let network: SocialNetwork
  public let rawValue: String

  public var id: String { "\(network.rawValue):\(rawValue)" }

  public init(network: SocialNetwork, rawValue: String) {
    self.network = network
    self.rawValue = rawValue
  }
}

public struct SocialAccount: Codable, Hashable, Sendable, Identifiable {
  public let id: SocialAccountID
  public var profileID: SocialProfileID?
  public var displayName: String
  public var handle: String
  public var avatarURL: URL?
  public var serviceURL: URL?

  public init(
    id: SocialAccountID,
    profileID: SocialProfileID? = nil,
    displayName: String,
    handle: String,
    avatarURL: URL? = nil,
    serviceURL: URL? = nil
  ) {
    self.id = id
    self.profileID = profileID
    self.displayName = displayName
    self.handle = handle
    self.avatarURL = avatarURL
    self.serviceURL = serviceURL
  }
}

