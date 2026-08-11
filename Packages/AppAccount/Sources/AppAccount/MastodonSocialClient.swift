import Foundation
import Models
import NetworkClient
import SocialCore

public final class MastodonSocialClient: SocialClient, Sendable {
  public let account: SocialAccount
  public let configuration: SocialClientConfiguration

  private let client: MastodonClient

  public init(appAccount: AppAccount, client: MastodonClient? = nil) {
    precondition(appAccount.network == .mastodon)
    self.client = client ?? MastodonClient(
      server: appAccount.server,
      oauthToken: appAccount.oauthToken
    )
    account = SocialAccount(
      id: appAccount.socialAccountID,
      displayName: appAccount.accountName ?? appAccount.server,
      handle: appAccount.accountName ?? appAccount.server,
      serviceURL: URL(string: "https://\(appAccount.server)")
    )
    configuration = SocialClientConfiguration(
      capabilities: [.dailyClient, .contentWarnings, .visibility, .polls],
      limits: SocialLimits(maximumTextLength: 500, maximumImageCount: 4)
    )
  }

  public func homeTimeline(cursor: SocialCursor?, limit: Int) async throws -> SocialPage<SocialPost> {
    try validate(cursor)
    let statuses: [Status] = try await client.get(
      endpoint: Timelines.home(
        sinceId: nil,
        maxId: cursor?.rawValue,
        minId: nil,
        limit: limit
      )
    )
    return SocialPage(
      elements: statuses.map(map),
      nextCursor: statuses.last.map { SocialCursor(network: .mastodon, rawValue: $0.id) }
    )
  }

  public func thread(containing postID: SocialPostID) async throws -> [SocialPost] {
    try validate(postID)
    async let status: Status = client.get(endpoint: Statuses.status(id: postID.rawValue))
    async let context: StatusContext = client.get(endpoint: Statuses.context(id: postID.rawValue))
    let (root, surrounding) = try await (status, context)
    return (surrounding.ancestors + [root] + surrounding.descendants).map(map)
  }

  public func profile(id: SocialProfileID) async throws -> SocialProfile {
    try validate(id)
    async let account: Account = client.get(endpoint: Accounts.accounts(id: id.rawValue))
    async let relationships: [Relationship] = client.get(
      endpoint: Accounts.relationships(ids: [id.rawValue])
    )
    let (value, values) = try await (account, relationships)
    return map(value, relationship: values.first)
  }

  public func posts(
    by profileID: SocialProfileID,
    cursor: SocialCursor?,
    limit: Int
  ) async throws -> SocialPage<SocialPost> {
    try validate(profileID)
    try validate(cursor)
    let statuses: [Status] = try await client.get(
      endpoint: Accounts.statuses(
        id: profileID.rawValue,
        sinceId: cursor?.rawValue,
        tag: nil,
        onlyMedia: false,
        excludeReplies: false,
        excludeReblogs: false,
        pinned: nil
      )
    )
    return SocialPage(
      elements: Array(statuses.prefix(limit)).map(map),
      nextCursor: statuses.last.map { SocialCursor(network: .mastodon, rawValue: $0.id) }
    )
  }

  public func publish(_ draft: SocialPostDraft, idempotencyKey: String) async throws -> SocialPost {
    try validate(draft.replyTo)
    try validate(draft.quoteOf)

    var mediaIDs: [String] = []
    for image in draft.images {
      let attachment: MediaAttachment = try await client.mediaUpload(
        endpoint: Media.medias,
        version: .v2,
        method: "POST",
        mimeType: image.mimeType,
        filename: "file",
        data: image.data
      )
      mediaIDs.append(attachment.id)
    }

    let visibility = draft.visibility.flatMap(Visibility.init(rawValue:)) ?? .pub
    let status: Status = try await client.post(
      endpoint: Statuses.postStatus(
        json: StatusData(
          status: draft.text,
          visibility: visibility,
          inReplyToId: draft.replyTo?.rawValue,
          spoilerText: draft.contentWarning,
          mediaIds: mediaIDs.isEmpty ? nil : mediaIDs,
          language: draft.languages.first,
          quotedStatusId: draft.quoteOf?.rawValue
        )
      )
    )
    return map(status)
  }

  public func set(_ interaction: SocialInteraction, enabled: Bool, for post: SocialPost) async throws {
    try validate(post.id)
    let endpoint: Endpoint
    switch (interaction, enabled) {
    case (.like, true): endpoint = Statuses.favorite(id: post.id.rawValue)
    case (.like, false): endpoint = Statuses.unfavorite(id: post.id.rawValue)
    case (.repost, true): endpoint = Statuses.reblog(id: post.id.rawValue)
    case (.repost, false): endpoint = Statuses.unreblog(id: post.id.rawValue)
    case (.bookmark, true): endpoint = Statuses.bookmark(id: post.id.rawValue)
    case (.bookmark, false): endpoint = Statuses.unbookmark(id: post.id.rawValue)
    }
    let _: Status = try await client.post(endpoint: endpoint)
  }

  public func set(
    _ relationship: SocialProfileRelationship,
    enabled: Bool,
    for profile: SocialProfile
  ) async throws {
    try validate(profile.id)
    let endpoint: Endpoint
    switch (relationship, enabled) {
    case (.follow, true): endpoint = Accounts.follow(id: profile.id.rawValue, notify: false, reblogs: true)
    case (.follow, false): endpoint = Accounts.unfollow(id: profile.id.rawValue)
    case (.mute, true): endpoint = Accounts.mute(id: profile.id.rawValue, json: MuteData(duration: 0))
    case (.mute, false): endpoint = Accounts.unmute(id: profile.id.rawValue)
    case (.block, true): endpoint = Accounts.block(id: profile.id.rawValue)
    case (.block, false): endpoint = Accounts.unblock(id: profile.id.rawValue)
    }
    let _: Relationship = try await client.post(endpoint: endpoint)
  }

  public func search(
    query: String,
    scopes: Set<SocialSearchScope>,
    limit: Int
  ) async throws -> SocialSearchResults {
    let results: SearchResults = try await client.get(
      endpoint: Search.search(query: query, type: nil, offset: nil, following: nil)
    )
    return SocialSearchResults(
      posts: scopes.contains(.posts) ? Array(results.statuses.prefix(limit)).map(map) : [],
      profiles: scopes.contains(.people) ? Array(results.accounts.prefix(limit)).map(map) : []
    )
  }

  public func notifications(cursor: SocialCursor?, limit: Int) async throws -> SocialPage<SocialNotification> {
    try validate(cursor)
    let values: [Models.Notification] = try await client.get(
      endpoint: Notifications.notifications(
        minId: nil,
        maxId: cursor?.rawValue,
        types: nil,
        limit: limit
      )
    )
    return SocialPage(
      elements: values.map(map),
      nextCursor: values.last.map { SocialCursor(network: .mastodon, rawValue: $0.id) }
    )
  }

  public func markNotificationsRead(through notificationID: String?) async throws {
    if let notificationID {
      let _: Marker = try await client.post(
        endpoint: Markers.markNotifications(lastReadId: notificationID)
      )
    } else {
      _ = try await client.post(endpoint: Notifications.clear)
    }
  }

  public func report(profile: SocialProfile, post: SocialPost?, reason: String) async throws {
    try validate(profile.id)
    if let post { try validate(post.id) }
    _ = try await client.post(
      endpoint: Statuses.report(
        accountId: profile.id.rawValue,
        statusId: post?.id.rawValue ?? "",
        comment: reason
      )
    )
  }

  private func map(_ status: Status) -> SocialPost {
    let displayed = status.reblogAsAsStatus ?? status
    return SocialPost(
      id: SocialPostID(network: .mastodon, rawValue: displayed.id),
      author: map(displayed.account),
      text: displayed.content.asRawText,
      contentWarning: displayed.spoilerText.asRawText.nilIfEmpty,
      createdAt: displayed.createdAt.asDate,
      canonicalURL: displayed.url.flatMap(URL.init(string:)),
      attachments: displayed.mediaAttachments.compactMap(map),
      replyTo: displayed.inReplyToId.map { SocialPostID(network: .mastodon, rawValue: $0) },
      likeCount: displayed.favouritesCount,
      repostCount: displayed.reblogsCount,
      replyCount: displayed.repliesCount,
      viewer: SocialPostViewerState(
        isLiked: displayed.favourited ?? false,
        isReposted: displayed.reblogged ?? false,
        isBookmarked: displayed.bookmarked ?? false
      ),
      moderation: SocialModeration(
        visibility: displayed.isHidden ? .hide : (displayed.sensitive ? .warn : .show),
        reason: displayed.sensitive ? "Sensitive content" : nil
      ),
      sourceAccountID: account.id,
      version: displayed.editedAt?.asDate.ISO8601Format()
    )
  }

  private func map(_ value: Account) -> SocialProfile {
    map(value, relationship: nil)
  }

  private func map(
    _ value: Account,
    relationship: Relationship?
  ) -> SocialProfile {
    SocialProfile(
      id: SocialProfileID(network: .mastodon, rawValue: value.id),
      displayName: value.displayName.nilIfEmpty ?? value.username,
      handle: value.acct,
      biography: value.note.asRawText.nilIfEmpty,
      avatarURL: value.avatar,
      bannerURL: value.header,
      followerCount: value.followersCount,
      followingCount: value.followingCount,
      postCount: value.statusesCount,
      viewer: SocialProfileViewerState(
        isFollowing: relationship?.following ?? false,
        isFollowedBy: relationship?.followedBy ?? false,
        isMuted: relationship?.muting ?? false,
        isBlocked: relationship?.blocking ?? false
      )
    )
  }

  private func map(_ value: MediaAttachment) -> SocialAttachment? {
    guard let url = value.url ?? value.previewUrl else { return nil }
    let kind: SocialAttachmentKind
    switch value.supportedType {
    case .image: kind = .image
    case .gifv: kind = .animatedImage
    case .video: kind = .video
    case .audio: kind = .audio
    case nil: return nil
    }
    return SocialAttachment(
      id: value.id,
      kind: kind,
      url: url,
      previewURL: value.previewUrl,
      alternativeText: value.description,
      width: value.meta?.original?.width,
      height: value.meta?.original?.height
    )
  }

  private func map(_ value: Models.Notification) -> SocialNotification {
    let kind: SocialNotificationKind
    switch value.supportedType {
    case .mention: kind = .mention
    case .reblog: kind = .repost
    case .favourite: kind = .like
    case .follow, .follow_request: kind = .follow
    case .quote, .quoted_update: kind = .quote
    case .status, .poll, .update, nil: kind = .unknown
    }
    return SocialNotification(
      id: "mastodon:\(value.id)",
      network: .mastodon,
      kind: kind,
      createdAt: value.createdAt.asDate,
      actor: map(value.account),
      post: value.status.map(map)
    )
  }

  private func validate(_ cursor: SocialCursor?) throws {
    if let cursor, cursor.network != .mastodon { throw SocialAdapterError.wrongNetwork }
  }

  private func validate(_ id: SocialPostID?) throws {
    if let id, id.network != .mastodon { throw SocialAdapterError.wrongNetwork }
  }

  private func validate(_ id: SocialProfileID) throws {
    guard id.network == .mastodon else { throw SocialAdapterError.wrongNetwork }
  }
}

public enum SocialAdapterError: Error, Sendable {
  case wrongNetwork
}

extension AppAccount {
  public var socialAccountID: SocialAccountID {
    switch network {
    case .mastodon:
      SocialAccountID(network: .mastodon, rawValue: id)
    case .bluesky:
      SocialAccountID(network: .bluesky, rawValue: credentialReference ?? id)
    }
  }
}

private extension Optional where Wrapped == String {
  var nilIfEmpty: String? {
    guard let self, !self.isEmpty else { return nil }
    return self
  }
}

private extension String {
  var nilIfEmpty: String? { isEmpty ? nil : self }
}
