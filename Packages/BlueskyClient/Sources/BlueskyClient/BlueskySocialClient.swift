@preconcurrency import ATProtoKit
import CryptoKit
import Foundation
import SocialCore

public final class BlueskySocialClient: SocialClient, Sendable {
  public let account: SocialAccount
  public let configuration: SocialClientConfiguration

  private let transport: BlueskyXRPCTransport
  private let repositoryDID: String

  public init(account: SocialAccount, transport: BlueskyXRPCTransport) {
    precondition(account.id.network == .bluesky)
    self.account = account
    self.transport = transport
    repositoryDID = account.id.rawValue
    configuration = SocialClientConfiguration(
      capabilities: .dailyClient,
      limits: SocialLimits(
        maximumTextLength: 300,
        maximumImageCount: 4,
        maximumImageBytes: 2_000_000
      )
    )
  }

  public func homeTimeline(
    cursor: SocialCursor?,
    limit: Int
  ) async throws -> SocialPage<SocialPost> {
    try validate(cursor)
    let output: BlueskyTimelineOutput = try await transport.get(
      "app.bsky.feed.getTimeline",
      query: query(cursor: cursor, limit: limit)
    )
    return SocialPage(
      elements: output.feed.map { BlueskyMapper.post($0.post, accountID: account.id) },
      nextCursor: output.cursor.map { SocialCursor(network: .bluesky, rawValue: $0) }
    )
  }

  public func thread(containing postID: SocialPostID) async throws -> [SocialPost] {
    try validate(postID)
    let output: BlueskyThreadOutput = try await transport.get(
      "app.bsky.feed.getPostThread",
      query: [URLQueryItem(name: "uri", value: postID.rawValue)]
    )
    return BlueskyMapper.flattenThread(output.thread, accountID: account.id)
  }

  public func profile(id: SocialProfileID) async throws -> SocialProfile {
    try validate(id)
    let value: BlueskyProfileView = try await transport.get(
      "app.bsky.actor.getProfile",
      query: [URLQueryItem(name: "actor", value: id.rawValue)]
    )
    return BlueskyMapper.profile(value)
  }

  public func posts(
    by profileID: SocialProfileID,
    cursor: SocialCursor?,
    limit: Int
  ) async throws -> SocialPage<SocialPost> {
    try validate(profileID)
    try validate(cursor)
    var items = query(cursor: cursor, limit: limit)
    items.append(URLQueryItem(name: "actor", value: profileID.rawValue))
    let output: BlueskyAuthorFeedOutput = try await transport.get(
      "app.bsky.feed.getAuthorFeed",
      query: items
    )
    return SocialPage(
      elements: output.feed.map { BlueskyMapper.post($0.post, accountID: account.id) },
      nextCursor: output.cursor.map { SocialCursor(network: .bluesky, rawValue: $0) }
    )
  }

  public func publish(
    _ draft: SocialPostDraft,
    idempotencyKey: String
  ) async throws -> SocialPost {
    var record: [String: JSONValue] = [
      "$type": .string("app.bsky.feed.post"),
      "createdAt": .string(iso8601(.now)),
      "text": .string(draft.text),
    ]
    if !draft.languages.isEmpty {
      record["langs"] = .array(draft.languages.map(JSONValue.string))
    }
    let facets = try await facets(for: draft.text)
    if !facets.isEmpty { record["facets"] = .array(facets) }
    if let reply = try replyValue(for: draft) { record["reply"] = reply }
    if let embed = try await embedValue(for: draft) { record["embed"] = embed }

    let response: BlueskyCreateRecordResponse = try await transport.post(
      "com.atproto.repo.createRecord",
      body: JSONValue.object([
        "collection": .string("app.bsky.feed.post"),
        "record": .object(record),
        "repo": .string(repositoryDID),
        "rkey": .string(recordKey(for: idempotencyKey)),
        "validate": .boolean(true),
      ])
    )
    let output: BlueskyPostsOutput = try await transport.get(
      "app.bsky.feed.getPosts",
      query: [URLQueryItem(name: "uris", value: response.uri)]
    )
    guard let post = output.posts.first else { throw BlueskyXRPCError.invalidResponse }
    return BlueskyMapper.post(post, accountID: account.id)
  }

  public func set(
    _ interaction: SocialInteraction,
    enabled: Bool,
    for post: SocialPost
  ) async throws {
    try validate(post.id)
    switch interaction {
    case .like:
      try await setActionRecord(
        collection: "app.bsky.feed.like",
        existingURI: post.viewer.likeRecordID,
        enabled: enabled,
        subject: post
      )
    case .repost:
      try await setActionRecord(
        collection: "app.bsky.feed.repost",
        existingURI: post.viewer.repostRecordID,
        enabled: enabled,
        subject: post
      )
    case .bookmark:
      let nsid = enabled ? "app.bsky.bookmark.createBookmark" : "app.bsky.bookmark.deleteBookmark"
      try await transport.postWithoutResponse(
        nsid,
        body: JSONValue.object([
          "uri": .string(post.id.rawValue),
          "cid": post.version.map(JSONValue.string) ?? .null,
        ])
      )
    }
  }

  public func set(
    _ relationship: SocialProfileRelationship,
    enabled: Bool,
    for profile: SocialProfile
  ) async throws {
    try validate(profile.id)
    switch relationship {
    case .follow:
      try await setRelationshipRecord(
        collection: "app.bsky.graph.follow",
        existingURI: profile.viewer.followRecordID,
        enabled: enabled,
        subjectDID: profile.id.rawValue
      )
    case .block:
      try await setRelationshipRecord(
        collection: "app.bsky.graph.block",
        existingURI: profile.viewer.blockRecordID,
        enabled: enabled,
        subjectDID: profile.id.rawValue
      )
    case .mute:
      try await transport.postWithoutResponse(
        enabled ? "app.bsky.graph.muteActor" : "app.bsky.graph.unmuteActor",
        body: JSONValue.object(["actor": .string(profile.id.rawValue)])
      )
    }
  }

  public func search(
    query: String,
    scopes: Set<SocialSearchScope>,
    limit: Int
  ) async throws -> SocialSearchResults {
    async let posts: [SocialPost] = searchPostsIfNeeded(query: query, scopes: scopes, limit: limit)
    async let profiles: [SocialProfile] = searchProfilesIfNeeded(
      query: query,
      scopes: scopes,
      limit: limit
    )
    return try await SocialSearchResults(posts: posts, profiles: profiles)
  }

  public func notifications(
    cursor: SocialCursor?,
    limit: Int
  ) async throws -> SocialPage<SocialNotification> {
    try validate(cursor)
    let output: BlueskyNotificationsOutput = try await transport.get(
      "app.bsky.notification.listNotifications",
      query: query(cursor: cursor, limit: limit)
    )
    return SocialPage(
      elements: output.notifications.map {
        BlueskyMapper.notification($0, accountID: account.id)
      },
      nextCursor: output.cursor.map { SocialCursor(network: .bluesky, rawValue: $0) }
    )
  }

  public func markNotificationsRead(through notificationID: String?) async throws {
    try await transport.postWithoutResponse(
      "app.bsky.notification.updateSeen",
      body: JSONValue.object(["seenAt": .string(iso8601(.now))])
    )
  }

  public func report(
    profile: SocialProfile,
    post: SocialPost?,
    reason: String
  ) async throws {
    try validate(profile.id)
    if let post { try validate(post.id) }
    let subject: JSONValue
    if let post, let cid = post.version {
      subject = .object([
        "$type": .string("com.atproto.repo.strongRef"),
        "cid": .string(cid),
        "uri": .string(post.id.rawValue),
      ])
    } else {
      subject = .object([
        "$type": .string("com.atproto.admin.defs#repoRef"),
        "did": .string(profile.id.rawValue),
      ])
    }
    let _: JSONValue = try await transport.post(
      "com.atproto.moderation.createReport",
      body: JSONValue.object([
        "reason": .string(reason),
        "reasonType": .string("com.atproto.moderation.defs#reasonOther"),
        "subject": subject,
      ])
    )
  }

  private func searchPostsIfNeeded(
    query: String,
    scopes: Set<SocialSearchScope>,
    limit: Int
  ) async throws -> [SocialPost] {
    guard scopes.contains(.posts) else { return [] }
    let output: BlueskySearchPostsOutput = try await transport.get(
      "app.bsky.feed.searchPosts",
      query: [
        URLQueryItem(name: "q", value: query),
        URLQueryItem(name: "limit", value: String(clampedLimit(limit))),
      ]
    )
    return output.posts.map { BlueskyMapper.post($0, accountID: account.id) }
  }

  private func searchProfilesIfNeeded(
    query: String,
    scopes: Set<SocialSearchScope>,
    limit: Int
  ) async throws -> [SocialProfile] {
    guard scopes.contains(.people) else { return [] }
    let output: BlueskySearchActorsOutput = try await transport.get(
      "app.bsky.actor.searchActors",
      query: [
        URLQueryItem(name: "q", value: query),
        URLQueryItem(name: "limit", value: String(clampedLimit(limit))),
      ]
    )
    return output.actors.map(BlueskyMapper.profile)
  }

  private func setActionRecord(
    collection: String,
    existingURI: String?,
    enabled: Bool,
    subject: SocialPost
  ) async throws {
    if enabled {
      guard let cid = subject.version else { throw BlueskyXRPCError.invalidResponse }
      let _: BlueskyCreateRecordResponse = try await transport.post(
        "com.atproto.repo.createRecord",
        body: JSONValue.object([
          "collection": .string(collection),
          "record": .object([
            "$type": .string(collection),
            "createdAt": .string(iso8601(.now)),
            "subject": .object([
              "cid": .string(cid),
              "uri": .string(subject.id.rawValue),
            ]),
          ]),
          "repo": .string(repositoryDID),
        ])
      )
    } else if let existingURI {
      try await deleteRecord(uri: existingURI)
    }
  }

  private func setRelationshipRecord(
    collection: String,
    existingURI: String?,
    enabled: Bool,
    subjectDID: String
  ) async throws {
    if enabled {
      let _: BlueskyCreateRecordResponse = try await transport.post(
        "com.atproto.repo.createRecord",
        body: JSONValue.object([
          "collection": .string(collection),
          "record": .object([
            "$type": .string(collection),
            "createdAt": .string(iso8601(.now)),
            "subject": .string(subjectDID),
          ]),
          "repo": .string(repositoryDID),
        ])
      )
    } else if let existingURI {
      try await deleteRecord(uri: existingURI)
    }
  }

  private func deleteRecord(uri: String) async throws {
    let parts = uri.split(separator: "/")
    guard parts.count >= 4 else { throw BlueskyXRPCError.invalidResponse }
    try await transport.postWithoutResponse(
      "com.atproto.repo.deleteRecord",
      body: JSONValue.object([
        "collection": .string(String(parts[2])),
        "repo": .string(repositoryDID),
        "rkey": .string(String(parts[3])),
      ])
    )
  }

  private func embedValue(for draft: SocialPostDraft) async throws -> JSONValue? {
    var media: JSONValue?
    if !draft.images.isEmpty {
      var images: [JSONValue] = []
      for image in draft.images {
        let upload: BlueskyUploadBlobResponse = try await transport.upload(
          "com.atproto.repo.uploadBlob",
          data: image.data,
          mimeType: image.mimeType
        )
        images.append(.object([
          "alt": .string(image.alternativeText ?? ""),
          "image": upload.blob,
        ]))
      }
      media = .object([
        "$type": .string("app.bsky.embed.images"),
        "images": .array(images),
      ])
    }
    var record: JSONValue?
    if let quote = draft.quoteOf, let cid = draft.quoteVersion {
      record = .object([
        "$type": .string("app.bsky.embed.record"),
        "record": .object(["cid": .string(cid), "uri": .string(quote.rawValue)]),
      ])
    }
    switch (record, media) {
    case let (record?, media?):
      return .object([
        "$type": .string("app.bsky.embed.recordWithMedia"),
        "media": media,
        "record": record,
      ])
    case let (record?, nil):
      return record
    case let (nil, media?):
      return media
    case (nil, nil):
      return nil
    }
  }

  private func replyValue(for draft: SocialPostDraft) throws -> JSONValue? {
    guard let parent = draft.replyTo else { return nil }
    guard let parentCID = draft.replyToVersion else { throw BlueskyXRPCError.invalidResponse }
    let root = draft.replyRoot ?? parent
    let rootCID = draft.replyRootVersion ?? parentCID
    return .object([
      "parent": .object(["cid": .string(parentCID), "uri": .string(parent.rawValue)]),
      "root": .object(["cid": .string(rootCID), "uri": .string(root.rawValue)]),
    ])
  }

  private func facets(for text: String) async throws -> [JSONValue] {
    var facets: [JSONValue] = []
    for link in ATFacetParser.parseURLs(from: text) {
      facets.append(facet(
        start: link.byteStart,
        end: link.byteEnd,
        feature: .object([
          "$type": .string("app.bsky.richtext.facet#link"),
          "uri": .string(link.uri),
        ])
      ))
    }
    for hashtag in ATFacetParser.parseHashtags(from: text) {
      facets.append(facet(
        start: hashtag.byteStart,
        end: hashtag.byteEnd,
        feature: .object([
          "$type": .string("app.bsky.richtext.facet#tag"),
          "tag": .string(String(hashtag.tag.dropFirst())),
        ])
      ))
    }
    for mention in ATFacetParser.parseMentions(from: text) {
      let handle = String(mention.mention.dropFirst())
      let result: ResolveHandleOutput = try await transport.get(
        "com.atproto.identity.resolveHandle",
        query: [URLQueryItem(name: "handle", value: handle)]
      )
      facets.append(facet(
        start: mention.byteStart,
        end: mention.byteEnd,
        feature: .object([
          "$type": .string("app.bsky.richtext.facet#mention"),
          "did": .string(result.did),
        ])
      ))
    }
    return facets.sorted { lhs, rhs in
      (lhs.objectValue?["index"]?.objectValue?["byteStart"]?.numberValue ?? 0)
        < (rhs.objectValue?["index"]?.objectValue?["byteStart"]?.numberValue ?? 0)
    }
  }

  private func facet(start: Int, end: Int, feature: JSONValue) -> JSONValue {
    .object([
      "features": .array([feature]),
      "index": .object([
        "byteEnd": .number(Double(end)),
        "byteStart": .number(Double(start)),
      ]),
    ])
  }

  private func query(cursor: SocialCursor?, limit: Int) -> [URLQueryItem] {
    var query = [URLQueryItem(name: "limit", value: String(clampedLimit(limit)))]
    if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor.rawValue)) }
    return query
  }

  private func clampedLimit(_ limit: Int) -> Int { min(max(limit, 1), 100) }

  private func iso8601(_ date: Date) -> String {
    Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(date)
  }

  private func recordKey(for idempotencyKey: String) -> String {
    let digest = SHA256.hash(data: Data(idempotencyKey.utf8))
    return digest.map { String(format: "%02x", $0) }.joined().prefix(24).description
  }

  private func validate(_ cursor: SocialCursor?) throws {
    if let cursor, cursor.network != .bluesky { throw BlueskyXRPCError.invalidCursor }
  }

  private func validate(_ id: SocialPostID) throws {
    guard id.network == .bluesky else { throw BlueskyXRPCError.invalidResponse }
  }

  private func validate(_ id: SocialProfileID) throws {
    guard id.network == .bluesky else { throw BlueskyXRPCError.invalidResponse }
  }
}

private struct BlueskyPostsOutput: Decodable, Sendable {
  let posts: [BlueskyPostView]
}

private struct ResolveHandleOutput: Decodable, Sendable {
  let did: String
}

private extension JSONValue {
  var numberValue: Double? {
    guard case let .number(value) = self else { return nil }
    return value
  }
}
