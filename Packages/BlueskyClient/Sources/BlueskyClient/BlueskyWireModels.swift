import Foundation

struct BlueskyTimelineOutput: Decodable, Sendable {
  let cursor: String?
  let feed: [BlueskyFeedItem]
}

struct BlueskyFeedItem: Decodable, Sendable {
  let post: BlueskyPostView
}

struct BlueskyAuthorFeedOutput: Decodable, Sendable {
  let cursor: String?
  let feed: [BlueskyFeedItem]
}

struct BlueskySearchPostsOutput: Decodable, Sendable {
  let cursor: String?
  let posts: [BlueskyPostView]
}

struct BlueskySearchActorsOutput: Decodable, Sendable {
  let cursor: String?
  let actors: [BlueskyProfileView]
}

struct BlueskyNotificationsOutput: Decodable, Sendable {
  let cursor: String?
  let notifications: [BlueskyNotificationView]
}

struct BlueskyThreadOutput: Decodable, Sendable {
  let thread: BlueskyThreadNode
}

indirect enum BlueskyThreadNode: Decodable, Sendable {
  case post(BlueskyThreadPost)
  case unavailable

  init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    if let post = try? container.decode(BlueskyThreadPost.self) {
      self = .post(post)
    } else {
      self = .unavailable
    }
  }
}

struct BlueskyThreadPost: Decodable, Sendable {
  let post: BlueskyPostView
  let parent: BlueskyThreadNode?
  let replies: [BlueskyThreadNode]?
}

struct BlueskyNotificationView: Decodable, Sendable {
  let uri: String
  let cid: String
  let author: BlueskyProfileView
  let reason: String
  let reasonSubject: String?
  let record: JSONValue
  let isRead: Bool
  let indexedAt: String
}

struct BlueskyPostView: Decodable, Sendable {
  let uri: String
  let cid: String
  let author: BlueskyProfileView
  let record: JSONValue
  let embed: BlueskyEmbedView?
  let replyCount: Int?
  let repostCount: Int?
  let likeCount: Int?
  let quoteCount: Int?
  let indexedAt: String
  let viewer: Viewer?
  let labels: [BlueskyLabel]?

  struct Viewer: Decodable, Sendable {
    let repost: String?
    let like: String?
    let threadMuted: Bool?
    let replyDisabled: Bool?
    let embeddingDisabled: Bool?
    let bookmarked: Bool?
  }
}

struct BlueskyProfileView: Decodable, Sendable {
  let did: String
  let handle: String
  let displayName: String?
  let description: String?
  let avatar: URL?
  let banner: URL?
  let followersCount: Int?
  let followsCount: Int?
  let postsCount: Int?
  let viewer: Viewer?
  let labels: [BlueskyLabel]?

  struct Viewer: Decodable, Sendable {
    let muted: Bool?
    let blockedBy: Bool?
    let blocking: String?
    let following: String?
    let followedBy: String?
  }
}

struct BlueskyLabel: Decodable, Sendable {
  let value: String
}

enum BlueskyEmbedView: Decodable, Sendable {
  case images([Image])
  case external(External)
  case record(BlueskyPostReferenceWire)
  case recordWithImages(BlueskyPostReferenceWire, [Image])
  case unsupported

  struct Image: Decodable, Sendable {
    let thumb: URL
    let fullsize: URL
    let alt: String
    let aspectRatio: AspectRatio?
  }

  struct AspectRatio: Decodable, Sendable {
    let width: Int
    let height: Int
  }

  struct ExternalContainer: Decodable, Sendable {
    let external: External
  }

  struct External: Decodable, Sendable {
    let uri: URL
    let title: String
    let description: String
    let thumb: URL?
  }

  struct ImagesContainer: Decodable, Sendable {
    let images: [Image]
  }

  struct RecordContainer: Decodable, Sendable {
    let record: BlueskyPostReferenceWire
  }

  struct RecordWithImagesContainer: Decodable, Sendable {
    let record: RecordContainer
    let media: ImagesContainer
  }

  init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    if let value = try? container.decode(RecordWithImagesContainer.self) {
      self = .recordWithImages(value.record.record, value.media.images)
    } else if let value = try? container.decode(ImagesContainer.self) {
      self = .images(value.images)
    } else if let value = try? container.decode(ExternalContainer.self) {
      self = .external(value.external)
    } else if let value = try? container.decode(RecordContainer.self) {
      self = .record(value.record)
    } else {
      self = .unsupported
    }
  }
}

struct BlueskyPostReferenceWire: Decodable, Sendable {
  let uri: String
  let cid: String
  let author: BlueskyProfileView
  let value: JSONValue
}

struct BlueskyCreateRecordResponse: Decodable, Sendable {
  let uri: String
  let cid: String
}

struct BlueskyUploadBlobResponse: Decodable, Sendable {
  let blob: JSONValue
}

enum JSONValue: Codable, Hashable, Sendable {
  case string(String)
  case number(Double)
  case boolean(Bool)
  case object([String: JSONValue])
  case array([JSONValue])
  case null

  init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() { self = .null }
    else if let value = try? container.decode(Bool.self) { self = .boolean(value) }
    else if let value = try? container.decode(Double.self) { self = .number(value) }
    else if let value = try? container.decode(String.self) { self = .string(value) }
    else if let value = try? container.decode([String: JSONValue].self) { self = .object(value) }
    else { self = .array(try container.decode([JSONValue].self)) }
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case let .string(value): try container.encode(value)
    case let .number(value): try container.encode(value)
    case let .boolean(value): try container.encode(value)
    case let .object(value): try container.encode(value)
    case let .array(value): try container.encode(value)
    case .null: try container.encodeNil()
    }
  }

  var objectValue: [String: JSONValue]? {
    guard case let .object(value) = self else { return nil }
    return value
  }

  var stringValue: String? {
    guard case let .string(value) = self else { return nil }
    return value
  }
}
