import Foundation

public struct SocialCursor: Codable, Hashable, Sendable {
  public let network: SocialNetwork
  public let rawValue: String

  public init(network: SocialNetwork, rawValue: String) {
    self.network = network
    self.rawValue = rawValue
  }
}

public struct SocialPage<Element: Codable & Hashable & Sendable>: Codable, Hashable, Sendable {
  public var elements: [Element]
  public var nextCursor: SocialCursor?

  public init(elements: [Element], nextCursor: SocialCursor? = nil) {
    self.elements = elements
    self.nextCursor = nextCursor
  }
}

public enum SocialInteraction: String, Codable, Hashable, Sendable {
  case like
  case repost
  case bookmark
}

public enum SocialProfileRelationship: String, Codable, Hashable, Sendable {
  case follow
  case mute
  case block
}

public enum SocialSearchScope: String, Codable, Hashable, Sendable {
  case posts
  case people
}

public struct SocialSearchResults: Codable, Hashable, Sendable {
  public var posts: [SocialPost]
  public var profiles: [SocialProfile]

  public init(posts: [SocialPost] = [], profiles: [SocialProfile] = []) {
    self.posts = posts
    self.profiles = profiles
  }
}

public enum SocialNotificationKind: String, Codable, Hashable, Sendable {
  case mention
  case reply
  case like
  case repost
  case follow
  case quote
  case moderation
  case unknown
}

public struct SocialNotification: Codable, Hashable, Sendable, Identifiable {
  public let id: String
  public var network: SocialNetwork
  public var kind: SocialNotificationKind
  public var createdAt: Date
  public var actor: SocialProfile
  public var post: SocialPost?
  public var isRead: Bool

  public init(
    id: String,
    network: SocialNetwork,
    kind: SocialNotificationKind,
    createdAt: Date,
    actor: SocialProfile,
    post: SocialPost? = nil,
    isRead: Bool = false
  ) {
    self.id = id
    self.network = network
    self.kind = kind
    self.createdAt = createdAt
    self.actor = actor
    self.post = post
    self.isRead = isRead
  }
}

public protocol SocialTimelineProviding: Sendable {
  func homeTimeline(cursor: SocialCursor?, limit: Int) async throws -> SocialPage<SocialPost>
  func thread(containing postID: SocialPostID) async throws -> [SocialPost]
}

public protocol SocialProfileProviding: Sendable {
  func profile(id: SocialProfileID) async throws -> SocialProfile
  func posts(by profileID: SocialProfileID, cursor: SocialCursor?, limit: Int) async throws -> SocialPage<SocialPost>
}

public protocol SocialPosting: Sendable {
  func publish(_ draft: SocialPostDraft, idempotencyKey: String) async throws -> SocialPost
}

public protocol SocialInteracting: Sendable {
  func set(_ interaction: SocialInteraction, enabled: Bool, for post: SocialPost) async throws
  func set(_ relationship: SocialProfileRelationship, enabled: Bool, for profile: SocialProfile) async throws
}

public protocol SocialSearching: Sendable {
  func search(query: String, scopes: Set<SocialSearchScope>, limit: Int) async throws -> SocialSearchResults
}

public protocol SocialNotificationProviding: Sendable {
  func notifications(cursor: SocialCursor?, limit: Int) async throws -> SocialPage<SocialNotification>
  func markNotificationsRead(through notificationID: String?) async throws
}

public protocol SocialModerating: Sendable {
  func report(profile: SocialProfile, post: SocialPost?, reason: String) async throws
}

public protocol SocialClient:
  SocialTimelineProviding,
  SocialProfileProviding,
  SocialPosting,
  SocialInteracting,
  SocialSearching,
  SocialNotificationProviding,
  SocialModerating
{
  var account: SocialAccount { get }
  var configuration: SocialClientConfiguration { get }
}
