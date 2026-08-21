import Foundation
import Testing

@testable import SocialCore

/// Contracts for cross-posting that half-succeeds. Retrying must never
/// duplicate the destination that already went through.
struct PublishOutcomeTests {
  @Test
  func reportsNoFailuresWhenEveryDestinationSucceeds() {
    let result = SocialPublishResult(outcomes: [
      mastodonID: .success(publishedPost(.mastodon)),
      blueskyID: .success(publishedPost(.bluesky)),
    ])

    #expect(result.failedAccountIDs.isEmpty)
  }

  @Test
  func namesOnlyTheFailedDestination() {
    let result = SocialPublishResult(outcomes: [
      mastodonID: .success(publishedPost(.mastodon)),
      blueskyID: .failure(message: "Upstream rejected the record", idempotencyKey: "key-1"),
    ])

    #expect(result.failedAccountIDs == [blueskyID])
  }

  /// The retry reuses the original key, so a request that actually landed
  /// server-side is collapsed rather than posted twice.
  @Test
  func carriesTheIdempotencyKeyNeededToRetrySafely() {
    let result = SocialPublishResult(outcomes: [
      blueskyID: .failure(message: "Timed out", idempotencyKey: "key-42")
    ])

    guard case .failure(_, let idempotencyKey) = result.outcomes[blueskyID] else {
      Issue.record("Expected a failure outcome for the Bluesky destination")
      return
    }
    #expect(idempotencyKey == "key-42")
  }

  @Test
  func reportsEveryDestinationWhenAllOfThemFail() {
    let result = SocialPublishResult(outcomes: [
      mastodonID: .failure(message: "Rate limited", idempotencyKey: "key-1"),
      blueskyID: .failure(message: "Rate limited", idempotencyKey: "key-2"),
    ])

    #expect(result.failedAccountIDs == [mastodonID, blueskyID])
  }

  @Test
  func distinguishesOutcomesForTheSameHandleOnDifferentNetworks() {
    // Same raw account name on both networks must not collapse into one key.
    let sharedMastodon = SocialAccountID(network: .mastodon, rawValue: "justin")
    let sharedBluesky = SocialAccountID(network: .bluesky, rawValue: "justin")
    let result = SocialPublishResult(outcomes: [
      sharedMastodon: .success(publishedPost(.mastodon)),
      sharedBluesky: .failure(message: "Nope", idempotencyKey: "key-9"),
    ])

    #expect(result.outcomes.count == 2)
    #expect(result.failedAccountIDs == [sharedBluesky])
  }
}

private let mastodonID = SocialAccountID(network: .mastodon, rawValue: "account")
private let blueskyID = SocialAccountID(network: .bluesky, rawValue: "account")

private func publishedPost(_ network: SocialNetwork) -> SocialPost {
  SocialPost(
    id: SocialPostID(network: network, rawValue: "published"),
    author: SocialProfile(
      id: SocialProfileID(network: network, rawValue: "author"),
      displayName: "Author",
      handle: "author.example"
    ),
    text: "Published",
    createdAt: Date(timeIntervalSince1970: 0),
    sourceAccountID: SocialAccountID(network: network, rawValue: "account")
  )
}
