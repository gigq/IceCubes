import Foundation
import Testing

@testable import SocialCore

/// Capabilities decide which controls a network's posts may show, so a wrong
/// bit means an action that cannot possibly succeed is offered to the user.
struct SocialCapabilitiesTests {
  @Test
  func everyCapabilityIsADistinctBit() {
    let all: [SocialCapabilities] = [
      .homeTimeline, .profiles, .threads, .textPosts, .imagePosts, .replies,
      .quotes, .likes, .reposts, .follows, .search, .notifications,
      .moderation, .contentWarnings, .visibility, .polls,
    ]

    #expect(Set(all.map(\.rawValue)).count == all.count)
    // Each is a single bit, so no capability silently implies another.
    #expect(all.allSatisfy { $0.rawValue.nonzeroBitCount == 1 })
  }

  @Test
  func dailyClientCoversTheSharedFeatureSet() {
    let expected: SocialCapabilities = [
      .homeTimeline, .profiles, .threads, .textPosts, .imagePosts, .replies,
      .quotes, .likes, .reposts, .follows, .search, .notifications, .moderation,
    ]

    #expect(SocialCapabilities.dailyClient == expected)
  }

  /// Polls, content warnings, and visibility are Mastodon-shaped and must not
  /// be assumed present just because an account is signed in.
  @Test
  func dailyClientExcludesNetworkSpecificFeatures() {
    #expect(!SocialCapabilities.dailyClient.contains(.polls))
    #expect(!SocialCapabilities.dailyClient.contains(.contentWarnings))
    #expect(!SocialCapabilities.dailyClient.contains(.visibility))
  }

  /// The composer offers only what every selected destination supports.
  @Test
  func intersectionYieldsTheSharedSubsetOfTwoNetworks() {
    let mastodon: SocialCapabilities = [.textPosts, .imagePosts, .polls, .contentWarnings]
    let bluesky: SocialCapabilities = [.textPosts, .imagePosts, .quotes]

    let shared = mastodon.intersection(bluesky)

    #expect(shared == [.textPosts, .imagePosts])
    #expect(!shared.contains(.polls))
    #expect(!shared.contains(.quotes))
  }

  @Test
  func emptyCapabilitiesContainNothing() {
    let none: SocialCapabilities = []

    #expect(!none.contains(.textPosts))
    #expect(none.intersection(.dailyClient).isEmpty)
  }

  @Test
  func survivesACodableRoundTrip() throws {
    let original = SocialCapabilities.dailyClient
    let decoded = try JSONDecoder().decode(
      SocialCapabilities.self,
      from: JSONEncoder().encode(original)
    )

    #expect(decoded == original)
  }
}
