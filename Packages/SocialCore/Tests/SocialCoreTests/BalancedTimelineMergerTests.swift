import Foundation
import Testing
@testable import SocialCore

struct BalancedTimelineMergerTests {
  @Test
  func alternatesNetworksWhilePreservingSourceOrder() {
    let mastodon = account(.mastodon)
    let bluesky = account(.bluesky)
    let base = Date(timeIntervalSince1970: 1_000)
    let mastodonPosts = [
      post("m1", account: mastodon, date: base.addingTimeInterval(4)),
      post("m2", account: mastodon, date: base.addingTimeInterval(2)),
      post("m3", account: mastodon, date: base),
    ]
    let blueskyPosts = [
      post("b1", account: bluesky, date: base.addingTimeInterval(3)),
      post("b2", account: bluesky, date: base.addingTimeInterval(1)),
    ]

    var merger = BalancedTimelineMerger()
    let merged = merger.merge([.mastodon: mastodonPosts, .bluesky: blueskyPosts])

    #expect(merged.map(\.id.rawValue) == ["m1", "b1", "m2", "b2", "m3"])
  }

  @Test
  func scopesEqualRemoteIdentifiersByNetwork() {
    let mastodonID = SocialPostID(network: .mastodon, rawValue: "same")
    let blueskyID = SocialPostID(network: .bluesky, rawValue: "same")

    #expect(mastodonID != blueskyID)
    #expect(Set([mastodonID, blueskyID]).count == 2)
  }

  @Test
  func removesDuplicatesWithoutReorderingTheSource() {
    let mastodon = account(.mastodon)
    let duplicate = post("m1", account: mastodon, date: .now)
    var merger = BalancedTimelineMerger()

    let merged = merger.merge([.mastodon: [duplicate, duplicate]])

    #expect(merged.map(\.id.rawValue) == ["m1"])
  }
}

private func account(_ network: SocialNetwork) -> SocialAccountID {
  SocialAccountID(network: network, rawValue: "account")
}

private func post(_ id: String, account: SocialAccountID, date: Date) -> SocialPost {
  SocialPost(
    id: SocialPostID(network: account.network, rawValue: id),
    author: SocialProfile(
      id: SocialProfileID(network: account.network, rawValue: "author"),
      displayName: "Author",
      handle: "author.example"
    ),
    text: id,
    createdAt: date,
    sourceAccountID: account
  )
}

