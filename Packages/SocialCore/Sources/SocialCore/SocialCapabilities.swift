import Foundation

public struct SocialCapabilities: OptionSet, Codable, Hashable, Sendable {
  public let rawValue: UInt64

  public init(rawValue: UInt64) {
    self.rawValue = rawValue
  }

  public static let homeTimeline = Self(rawValue: 1 << 0)
  public static let profiles = Self(rawValue: 1 << 1)
  public static let threads = Self(rawValue: 1 << 2)
  public static let textPosts = Self(rawValue: 1 << 3)
  public static let imagePosts = Self(rawValue: 1 << 4)
  public static let replies = Self(rawValue: 1 << 5)
  public static let quotes = Self(rawValue: 1 << 6)
  public static let likes = Self(rawValue: 1 << 7)
  public static let reposts = Self(rawValue: 1 << 8)
  public static let follows = Self(rawValue: 1 << 9)
  public static let search = Self(rawValue: 1 << 10)
  public static let notifications = Self(rawValue: 1 << 11)
  public static let moderation = Self(rawValue: 1 << 12)
  public static let contentWarnings = Self(rawValue: 1 << 13)
  public static let visibility = Self(rawValue: 1 << 14)
  public static let polls = Self(rawValue: 1 << 15)

  public static let dailyClient: Self = [
    .homeTimeline,
    .profiles,
    .threads,
    .textPosts,
    .imagePosts,
    .replies,
    .quotes,
    .likes,
    .reposts,
    .follows,
    .search,
    .notifications,
    .moderation,
  ]
}

public struct SocialLimits: Codable, Hashable, Sendable {
  public var maximumTextLength: Int
  public var maximumImageCount: Int
  public var maximumImageBytes: Int?

  public init(
    maximumTextLength: Int,
    maximumImageCount: Int,
    maximumImageBytes: Int? = nil
  ) {
    self.maximumTextLength = maximumTextLength
    self.maximumImageCount = maximumImageCount
    self.maximumImageBytes = maximumImageBytes
  }
}

public struct SocialClientConfiguration: Codable, Hashable, Sendable {
  public var capabilities: SocialCapabilities
  public var limits: SocialLimits

  public init(capabilities: SocialCapabilities, limits: SocialLimits) {
    self.capabilities = capabilities
    self.limits = limits
  }
}
