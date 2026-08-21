import Foundation
import Testing

@testable import SocialCore

/// Contracts for the unified home feed: one strictly chronological stream,
/// regardless of which network a post came from.
struct TimelineMergeContractTests {
  private let merger = ChronologicalTimelineMerger()

  /// Regression guard for the retired `BalancedTimelineMerger`, which alternated
  /// networks and therefore showed older posts above newer ones.
  @Test
  func neverAlternatesNetworksToBreakChronology() {
    let mastodon = accountID(.mastodon)
    let bluesky = accountID(.bluesky)
    let mastodonPosts = [
      post("m1", account: mastodon, offset: 100),
      post("m2", account: mastodon, offset: 99),
      post("m3", account: mastodon, offset: 98),
    ]
    let blueskyPosts = [
      post("b1", account: bluesky, offset: 10),
      post("b2", account: bluesky, offset: 9),
      post("b3", account: bluesky, offset: 8),
    ]

    let merged = merger.merge([.mastodon: mastodonPosts, .bluesky: blueskyPosts])

    #expect(merged.map(\.id.rawValue) == ["m1", "m2", "m3", "b1", "b2", "b3"])
  }

  @Test
  func sortsStrictlyNewestFirstAcrossNetworks() {
    let mastodon = accountID(.mastodon)
    let bluesky = accountID(.bluesky)
    let merged = merger.merge([
      .mastodon: [post("m-old", account: mastodon, offset: 1), post("m-new", account: mastodon, offset: 4)],
      .bluesky: [post("b-mid", account: bluesky, offset: 3), post("b-oldest", account: bluesky, offset: 0)],
    ])

    let timestamps = merged.map(\.createdAt)
    #expect(timestamps == timestamps.sorted(by: >))
    #expect(merged.map(\.id.rawValue) == ["m-new", "b-mid", "m-old", "b-oldest"])
  }

  /// Equal timestamps must not reorder between renders: unstable row order
  /// makes SwiftUI re-identify rows and the feed visibly jumps.
  @Test
  func breaksTimestampTiesDeterministically() {
    let mastodon = accountID(.mastodon)
    let bluesky = accountID(.bluesky)
    let pages: [SocialNetwork: [SocialPost]] = [
      .mastodon: [post("shared-time", account: mastodon, offset: 5)],
      .bluesky: [post("shared-time", account: bluesky, offset: 5)],
    ]

    let first = merger.merge(pages)
    #expect(first.count == 2)
    #expect(first.map(\.id.network) == [.bluesky, .mastodon])

    for _ in 0..<50 {
      #expect(merger.merge(pages).map(\.id) == first.map(\.id))
    }
  }

  /// A Mastodon-only user must see exactly their own timeline, untouched.
  @Test
  func passesThroughASingleNetworkUnchanged() {
    let mastodon = accountID(.mastodon)
    let posts = [
      post("m1", account: mastodon, offset: 3),
      post("m2", account: mastodon, offset: 2),
      post("m3", account: mastodon, offset: 1),
    ]

    #expect(merger.merge([.mastodon: posts]).map(\.id.rawValue) == ["m1", "m2", "m3"])
  }

  @Test
  func resortsASingleNetworkPageThatArrivesOutOfOrder() {
    let bluesky = accountID(.bluesky)
    let posts = [
      post("b-old", account: bluesky, offset: 1),
      post("b-new", account: bluesky, offset: 9),
      post("b-mid", account: bluesky, offset: 5),
    ]

    #expect(merger.merge([.bluesky: posts]).map(\.id.rawValue) == ["b-new", "b-mid", "b-old"])
  }

  @Test
  func returnsEmptyForNoPages() {
    #expect(merger.merge([:]).isEmpty)
    #expect(merger.merge([.mastodon: [], .bluesky: []]).isEmpty)
  }

  /// Mastodon and Bluesky IDs collide constantly in the wild; scoping by
  /// network is what stops one network's post from hiding the other's.
  @Test
  func keepsIdenticalRemoteIdentifiersFromDifferentNetworks() {
    let merged = merger.merge([
      .mastodon: [post("123", account: accountID(.mastodon), offset: 2)],
      .bluesky: [post("123", account: accountID(.bluesky), offset: 1)],
    ])

    #expect(merged.count == 2)
    #expect(Set(merged.map(\.id.network)) == [.mastodon, .bluesky])
  }

  /// Pagination overlap re-delivers a post; the newest copy is the one kept.
  @Test
  func collapsesDuplicateIdentifiersKeepingTheNewestCopy() {
    let mastodon = accountID(.mastodon)
    var stale = post("m1", account: mastodon, offset: 1)
    stale.text = "stale"
    var fresh = post("m1", account: mastodon, offset: 5)
    fresh.text = "fresh"

    let merged = merger.merge([.mastodon: [stale, fresh]])

    #expect(merged.count == 1)
    #expect(merged.first?.text == "fresh")
  }
}

private func accountID(_ network: SocialNetwork) -> SocialAccountID {
  SocialAccountID(network: network, rawValue: "account")
}

private func post(
  _ id: String,
  account: SocialAccountID,
  offset: TimeInterval
) -> SocialPost {
  SocialPost(
    id: SocialPostID(network: account.network, rawValue: id),
    author: SocialProfile(
      id: SocialProfileID(network: account.network, rawValue: "author"),
      displayName: "Author",
      handle: "author.example"
    ),
    text: id,
    createdAt: Date(timeIntervalSince1970: 1_000 + offset),
    sourceAccountID: account
  )
}
