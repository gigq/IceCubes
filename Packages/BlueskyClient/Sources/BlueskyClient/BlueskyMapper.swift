import Foundation
import SocialCore

enum BlueskyMapper {
  static func profile(_ value: BlueskyProfileView) -> SocialProfile {
    SocialProfile(
      id: SocialProfileID(network: .bluesky, rawValue: value.did),
      displayName: value.displayName?.nilIfEmpty ?? value.handle,
      handle: value.handle,
      biography: value.description,
      avatarURL: value.avatar,
      bannerURL: value.banner,
      followerCount: value.followersCount,
      followingCount: value.followsCount,
      postCount: value.postsCount,
      viewer: SocialProfileViewerState(
        isFollowing: value.viewer?.following != nil,
        isFollowedBy: value.viewer?.followedBy != nil,
        isMuted: value.viewer?.muted ?? false,
        isBlocked: value.viewer?.blocking != nil,
        followRecordID: value.viewer?.following,
        blockRecordID: value.viewer?.blocking
      )
    )
  }

  static func post(_ value: BlueskyPostView, accountID: SocialAccountID) -> SocialPost {
    let record = value.record.objectValue ?? [:]
    let text = record["text"]?.stringValue ?? ""
    let createdAt = parseDate(record["createdAt"]?.stringValue ?? value.indexedAt)
    let replyTo = record["reply"]?.objectValue?["parent"]?.objectValue?["uri"]?.stringValue
      .map { SocialPostID(network: .bluesky, rawValue: $0) }
    let replyRoot = record["reply"]?.objectValue?["root"]?.objectValue?["uri"]?.stringValue
      .map { SocialPostID(network: .bluesky, rawValue: $0) }
    let replyRootVersion = record["reply"]?.objectValue?["root"]?.objectValue?["cid"]?.stringValue
    let attachments = attachments(from: value.embed)
    let quotedPost = quotedPost(from: value.embed)
    let labels = value.labels?.map(\.value) ?? []

    return SocialPost(
      id: SocialPostID(network: .bluesky, rawValue: value.uri),
      author: profile(value.author),
      text: text,
      createdAt: createdAt,
      canonicalURL: blueskyURL(uri: value.uri, handle: value.author.handle),
      attachments: attachments,
      quotedPost: quotedPost,
      replyTo: replyTo,
      replyRoot: replyRoot,
      replyRootVersion: replyRootVersion,
      likeCount: value.likeCount ?? 0,
      repostCount: value.repostCount ?? 0,
      replyCount: value.replyCount ?? 0,
      viewer: SocialPostViewerState(
        isLiked: value.viewer?.like != nil,
        isReposted: value.viewer?.repost != nil,
        isBookmarked: value.viewer?.bookmarked ?? false,
        canReply: !(value.viewer?.replyDisabled ?? false),
        canQuote: !(value.viewer?.embeddingDisabled ?? false),
        likeRecordID: value.viewer?.like,
        repostRecordID: value.viewer?.repost
      ),
      moderation: SocialModeration(
        visibility: moderationVisibility(labels: labels),
        labels: labels,
        reason: labels.first
      ),
      sourceAccountID: accountID,
      version: value.cid
    )
  }

  static func notification(
    _ value: BlueskyNotificationView,
    accountID: SocialAccountID
  ) -> SocialNotification {
    let postView = BlueskyPostView(
      uri: value.uri,
      cid: value.cid,
      author: value.author,
      record: value.record,
      embed: nil,
      replyCount: nil,
      repostCount: nil,
      likeCount: nil,
      quoteCount: nil,
      indexedAt: value.indexedAt,
      viewer: nil,
      labels: nil
    )
    return SocialNotification(
      id: "bluesky:\(value.uri):\(value.reason):\(value.indexedAt)",
      network: .bluesky,
      kind: notificationKind(value.reason),
      createdAt: parseDate(value.indexedAt),
      actor: profile(value.author),
      post: value.reason == "follow" ? nil : post(postView, accountID: accountID),
      isRead: value.isRead
    )
  }

  static func flattenThread(_ node: BlueskyThreadNode, accountID: SocialAccountID) -> [SocialPost] {
    guard case let .post(thread) = node else { return [] }
    let parents = thread.parent.map { flattenThread($0, accountID: accountID) } ?? []
    let current = [post(thread.post, accountID: accountID)]
    let replies = (thread.replies ?? []).flatMap { flattenThread($0, accountID: accountID) }
    return parents + current + replies
  }

  private static func attachments(from embed: BlueskyEmbedView?) -> [SocialAttachment] {
    guard let embed else { return [] }
    switch embed {
    case let .images(images), let .recordWithImages(_, images):
      return images.map {
        SocialAttachment(
          id: $0.fullsize.absoluteString,
          kind: .image,
          url: $0.fullsize,
          previewURL: $0.thumb,
          alternativeText: $0.alt.nilIfEmpty,
          width: $0.aspectRatio?.width,
          height: $0.aspectRatio?.height
        )
      }
    case let .external(external):
      return [
        SocialAttachment(
          id: external.uri.absoluteString,
          kind: .externalLink,
          url: external.uri,
          previewURL: external.thumb,
          alternativeText: external.title
        )
      ]
    case .record, .unsupported:
      return []
    }
  }

  private static func quotedPost(from embed: BlueskyEmbedView?) -> SocialPostReference? {
    let record: BlueskyPostReferenceWire
    switch embed {
    case let .record(value), let .recordWithImages(value, _):
      record = value
    case .images, .external, .unsupported, nil:
      return nil
    }
    let text = record.value.objectValue?["text"]?.stringValue ?? ""
    return SocialPostReference(
      id: SocialPostID(network: .bluesky, rawValue: record.uri),
      author: profile(record.author),
      text: text,
      canonicalURL: blueskyURL(uri: record.uri, handle: record.author.handle)
    )
  }

  private static func notificationKind(_ value: String) -> SocialNotificationKind {
    switch value {
    case "mention": .mention
    case "reply": .reply
    case "like": .like
    case "repost": .repost
    case "follow": .follow
    case "quote": .quote
    default: .unknown
    }
  }

  private static func moderationVisibility(labels: [String]) -> SocialModerationVisibility {
    if labels.contains("!hide") { return .hide }
    return labels.isEmpty ? .show : .warn
  }

  private static func parseDate(_ value: String) -> Date {
    (try? Date(value, strategy: .iso8601)) ?? .distantPast
  }

  private static func blueskyURL(uri: String, handle: String) -> URL? {
    guard let recordKey = uri.split(separator: "/").last else { return nil }
    return URL(string: "https://bsky.app/profile/\(handle)/post/\(recordKey)")
  }
}

private extension String {
  var nilIfEmpty: String? { isEmpty ? nil : self }
}
