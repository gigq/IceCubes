import Foundation

public struct ChronologicalTimelineMerger: Sendable {
  public init() {}

  public func merge(_ pages: [SocialNetwork: [SocialPost]]) -> [SocialPost] {
    var result: [SocialPost] = []
    var seen: Set<SocialPostID> = []

    let sortedPosts = pages.values.joined().sorted { lhs, rhs in
      if lhs.createdAt != rhs.createdAt {
        return lhs.createdAt > rhs.createdAt
      }
      if lhs.id.network != rhs.id.network {
        return lhs.id.network.rawValue < rhs.id.network.rawValue
      }
      return lhs.id.rawValue < rhs.id.rawValue
    }

    for post in sortedPosts where seen.insert(post.id).inserted {
      result.append(post)
    }

    return result
  }
}
