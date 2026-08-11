import Foundation

public struct SocialProfile: Codable, Hashable, Sendable, Identifiable {
  public let id: SocialProfileID
  public var displayName: String
  public var handle: String
  public var biography: String?
  public var avatarURL: URL?
  public var bannerURL: URL?
  public var followerCount: Int?
  public var followingCount: Int?
  public var postCount: Int?
  public var viewer: SocialProfileViewerState

  public init(
    id: SocialProfileID,
    displayName: String,
    handle: String,
    biography: String? = nil,
    avatarURL: URL? = nil,
    bannerURL: URL? = nil,
    followerCount: Int? = nil,
    followingCount: Int? = nil,
    postCount: Int? = nil,
    viewer: SocialProfileViewerState = .init()
  ) {
    self.id = id
    self.displayName = displayName
    self.handle = handle
    self.biography = biography
    self.avatarURL = avatarURL
    self.bannerURL = bannerURL
    self.followerCount = followerCount
    self.followingCount = followingCount
    self.postCount = postCount
    self.viewer = viewer
  }
}

public struct SocialProfileViewerState: Codable, Hashable, Sendable {
  public var isFollowing: Bool
  public var isFollowedBy: Bool
  public var isMuted: Bool
  public var isBlocked: Bool
  public var followRecordID: String?
  public var blockRecordID: String?

  public init(
    isFollowing: Bool = false,
    isFollowedBy: Bool = false,
    isMuted: Bool = false,
    isBlocked: Bool = false,
    followRecordID: String? = nil,
    blockRecordID: String? = nil
  ) {
    self.isFollowing = isFollowing
    self.isFollowedBy = isFollowedBy
    self.isMuted = isMuted
    self.isBlocked = isBlocked
    self.followRecordID = followRecordID
    self.blockRecordID = blockRecordID
  }
}

public enum SocialAttachmentKind: String, Codable, Hashable, Sendable {
  case image
  case video
  case animatedImage
  case audio
  case externalLink
}

public struct SocialAttachment: Codable, Hashable, Sendable, Identifiable {
  public let id: String
  public var kind: SocialAttachmentKind
  public var url: URL
  public var previewURL: URL?
  public var alternativeText: String?
  public var width: Int?
  public var height: Int?

  public init(
    id: String,
    kind: SocialAttachmentKind,
    url: URL,
    previewURL: URL? = nil,
    alternativeText: String? = nil,
    width: Int? = nil,
    height: Int? = nil
  ) {
    self.id = id
    self.kind = kind
    self.url = url
    self.previewURL = previewURL
    self.alternativeText = alternativeText
    self.width = width
    self.height = height
  }
}

public enum SocialModerationVisibility: String, Codable, Hashable, Sendable {
  case show
  case warn
  case hide
}

public struct SocialModeration: Codable, Hashable, Sendable {
  public var visibility: SocialModerationVisibility
  public var labels: [String]
  public var reason: String?

  public init(
    visibility: SocialModerationVisibility = .show,
    labels: [String] = [],
    reason: String? = nil
  ) {
    self.visibility = visibility
    self.labels = labels
    self.reason = reason
  }
}

public struct SocialPostReference: Codable, Hashable, Sendable {
  public let id: SocialPostID
  public var author: SocialProfile
  public var text: String
  public var canonicalURL: URL?

  public init(
    id: SocialPostID,
    author: SocialProfile,
    text: String,
    canonicalURL: URL? = nil
  ) {
    self.id = id
    self.author = author
    self.text = text
    self.canonicalURL = canonicalURL
  }
}

public struct SocialPostViewerState: Codable, Hashable, Sendable {
  public var isLiked: Bool
  public var isReposted: Bool
  public var isBookmarked: Bool
  public var canReply: Bool
  public var canQuote: Bool
  public var likeRecordID: String?
  public var repostRecordID: String?

  public init(
    isLiked: Bool = false,
    isReposted: Bool = false,
    isBookmarked: Bool = false,
    canReply: Bool = true,
    canQuote: Bool = true,
    likeRecordID: String? = nil,
    repostRecordID: String? = nil
  ) {
    self.isLiked = isLiked
    self.isReposted = isReposted
    self.isBookmarked = isBookmarked
    self.canReply = canReply
    self.canQuote = canQuote
    self.likeRecordID = likeRecordID
    self.repostRecordID = repostRecordID
  }
}

public struct SocialPost: Codable, Hashable, Sendable, Identifiable {
  public let id: SocialPostID
  public var author: SocialProfile
  public var text: String
  public var contentWarning: String?
  public var createdAt: Date
  public var canonicalURL: URL?
  public var attachments: [SocialAttachment]
  public var quotedPost: SocialPostReference?
  public var replyTo: SocialPostID?
  public var replyRoot: SocialPostID?
  public var replyRootVersion: String?
  public var likeCount: Int
  public var repostCount: Int
  public var replyCount: Int
  public var viewer: SocialPostViewerState
  public var moderation: SocialModeration
  public var sourceAccountID: SocialAccountID
  public var version: String?

  public init(
    id: SocialPostID,
    author: SocialProfile,
    text: String,
    contentWarning: String? = nil,
    createdAt: Date,
    canonicalURL: URL? = nil,
    attachments: [SocialAttachment] = [],
    quotedPost: SocialPostReference? = nil,
    replyTo: SocialPostID? = nil,
    replyRoot: SocialPostID? = nil,
    replyRootVersion: String? = nil,
    likeCount: Int = 0,
    repostCount: Int = 0,
    replyCount: Int = 0,
    viewer: SocialPostViewerState = .init(),
    moderation: SocialModeration = .init(),
    sourceAccountID: SocialAccountID,
    version: String? = nil
  ) {
    precondition(id.network == sourceAccountID.network)
    self.id = id
    self.author = author
    self.text = text
    self.contentWarning = contentWarning
    self.createdAt = createdAt
    self.canonicalURL = canonicalURL
    self.attachments = attachments
    self.quotedPost = quotedPost
    self.replyTo = replyTo
    self.replyRoot = replyRoot
    self.replyRootVersion = replyRootVersion
    self.likeCount = likeCount
    self.repostCount = repostCount
    self.replyCount = replyCount
    self.viewer = viewer
    self.moderation = moderation
    self.sourceAccountID = sourceAccountID
    self.version = version
  }
}
