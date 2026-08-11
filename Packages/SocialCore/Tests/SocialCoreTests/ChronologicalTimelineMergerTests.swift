import Foundation
import Testing
@testable import SocialCore

struct ChronologicalTimelineMergerTests {
  @Test
  func ordersEveryNetworkByTimestamp() {
    let mastodon = account(.mastodon)
    let bluesky = account(.bluesky)
    let base = Date(timeIntervalSince1970: 1_000)
    let mastodonPosts = [
      post("m2", account: mastodon, date: base.addingTimeInterval(8)),
      post("m1", account: mastodon, date: base.addingTimeInterval(9)),
    ]
    let blueskyPosts = [
      post("b1", account: bluesky, date: base.addingTimeInterval(10)),
      post("b2", account: bluesky, date: base),
    ]

    let merger = ChronologicalTimelineMerger()
    let merged = merger.merge([.mastodon: mastodonPosts, .bluesky: blueskyPosts])

    #expect(merged.map(\.id.rawValue) == ["b1", "m1", "m2", "b2"])
  }

  @Test
  func scopesEqualRemoteIdentifiersByNetwork() {
    let mastodonID = SocialPostID(network: .mastodon, rawValue: "same")
    let blueskyID = SocialPostID(network: .bluesky, rawValue: "same")

    #expect(mastodonID != blueskyID)
    #expect(Set([mastodonID, blueskyID]).count == 2)
  }

  @Test
  func removesDuplicatePosts() {
    let mastodon = account(.mastodon)
    let duplicate = post("m1", account: mastodon, date: .now)
    let merger = ChronologicalTimelineMerger()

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
