import Foundation

public struct BalancedTimelineMerger: Codable, Equatable, Sendable {
  public private(set) var nextNetwork: SocialNetwork?

  public init(nextNetwork: SocialNetwork? = nil) {
    self.nextNetwork = nextNetwork
  }

  public mutating func merge(_ pages: [SocialNetwork: [SocialPost]]) -> [SocialPost] {
    var queues = pages
    var result: [SocialPost] = []
    var seen: Set<SocialPostID> = []

    let populatedNetworks = SocialNetwork.allCases.filter { !(queues[$0] ?? []).isEmpty }
    guard !populatedNetworks.isEmpty else { return [] }

    var selectedNetwork = nextNetwork.flatMap { populatedNetworks.contains($0) ? $0 : nil }
      ?? populatedNetworks.max { lhs, rhs in
        (queues[lhs]?.first?.createdAt ?? .distantPast) <
          (queues[rhs]?.first?.createdAt ?? .distantPast)
      }

    while queues.values.contains(where: { !$0.isEmpty }) {
      guard let network = selectedNetwork else { break }
      if var queue = queues[network], !queue.isEmpty {
        let post = queue.removeFirst()
        queues[network] = queue
        if seen.insert(post.id).inserted {
          result.append(post)
        }
      }

      let alternatives = SocialNetwork.allCases.filter {
        $0 != network && !(queues[$0] ?? []).isEmpty
      }
      if let alternative = alternatives.first {
        selectedNetwork = alternative
      } else if !(queues[network] ?? []).isEmpty {
        selectedNetwork = network
      } else {
        selectedNetwork = SocialNetwork.allCases.first { !(queues[$0] ?? []).isEmpty }
      }
    }

    nextNetwork = selectedNetwork ?? SocialNetwork.allCases.first { network in
      network != result.last?.id.network
    }
    return result
  }
}

