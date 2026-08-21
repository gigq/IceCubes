import Foundation
import Testing

@testable import SocialCore

/// Contracts for signing in, switching, and signing out across two networks.
@MainActor
struct SessionLifecycleTests {
  @Test
  func firstSignInOfANetworkBecomesItsActiveAccount() {
    let registry = SocialSessionRegistry()
    let client = StubSocialClient(account: socialAccount(.bluesky, "one"))

    registry.register(client)

    #expect(registry.accounts.map(\.id) == [client.account.id])
    #expect(registry.activeAccountIDs[.bluesky] == client.account.id)
    #expect(registry.activeAccountIDs[.mastodon] == nil)
  }

  /// Adding a second account of the same network must not silently move the
  /// user off the identity they were already using.
  @Test
  func laterSignInDoesNotStealTheActiveSelection() {
    let registry = SocialSessionRegistry()
    let first = StubSocialClient(account: socialAccount(.mastodon, "one"))
    let second = StubSocialClient(account: socialAccount(.mastodon, "two"))

    registry.register(first)
    registry.register(second)

    #expect(registry.accounts.count == 2)
    #expect(registry.activeAccountIDs[.mastodon] == first.account.id)
  }

  /// Re-authenticating refreshes the stored profile in place instead of
  /// leaving two rows for the same identity in the account list.
  @Test
  func reRegisteringAnAccountUpdatesItInPlace() {
    let registry = SocialSessionRegistry()
    let accountID = SocialAccountID(network: .bluesky, rawValue: "one")
    registry.register(
      StubSocialClient(account: SocialAccount(id: accountID, displayName: "Old", handle: "old.example"))
    )
    registry.register(
      StubSocialClient(account: SocialAccount(id: accountID, displayName: "New", handle: "new.example"))
    )

    #expect(registry.accounts.count == 1)
    #expect(registry.accounts.first?.displayName == "New")
    #expect(registry.accounts.first?.handle == "new.example")
  }

  @Test
  func registeringExposesThatAccountsClient() {
    let registry = SocialSessionRegistry()
    let client = StubSocialClient(account: socialAccount(.bluesky, "one"))
    let absent = SocialAccountID(network: .mastodon, rawValue: "nobody")

    registry.register(client)

    #expect(registry.client(for: client.account.id) != nil)
    #expect(registry.client(for: absent) == nil)
  }

  @Test
  func signingOutDropsTheClientAsWellAsTheAccount() {
    let registry = SocialSessionRegistry()
    let client = StubSocialClient(account: socialAccount(.bluesky, "one"))
    registry.register(client)

    registry.remove(client.account.id)

    #expect(registry.accounts.isEmpty)
    #expect(registry.client(for: client.account.id) == nil)
    #expect(registry.activeAccountIDs[.bluesky] == nil)
  }

  /// Signing out of one network must leave the other network signed in —
  /// this is the path that strands a Bluesky-only user if it regresses.
  @Test
  func signingOutOfOneNetworkLeavesTheOtherActive() {
    let mastodon = socialAccount(.mastodon, "one")
    let bluesky = socialAccount(.bluesky, "one")
    let registry = SocialSessionRegistry(accounts: [mastodon, bluesky])

    registry.remove(mastodon.id)

    #expect(registry.activeAccountIDs[.mastodon] == nil)
    #expect(registry.activeAccountIDs[.bluesky] == bluesky.id)
    #expect(registry.activeAccounts.map(\.id) == [bluesky.id])
  }

  @Test
  func selectingAnUnknownAccountIsIgnored() {
    let mastodon = socialAccount(.mastodon, "one")
    let registry = SocialSessionRegistry(accounts: [mastodon])

    registry.select(SocialAccountID(network: .mastodon, rawValue: "ghost"))

    #expect(registry.activeAccountIDs[.mastodon] == mastodon.id)
  }

  /// A selection restored from storage can name an account that no longer
  /// exists; the registry must fall back rather than stay pointed at a ghost.
  @Test
  func normalizesAStaleRestoredSelection() {
    let bluesky = socialAccount(.bluesky, "real")
    let registry = SocialSessionRegistry(
      accounts: [bluesky],
      activeAccountIDs: [
        .bluesky: SocialAccountID(network: .bluesky, rawValue: "deleted"),
        .mastodon: SocialAccountID(network: .mastodon, rawValue: "deleted"),
      ]
    )

    #expect(registry.activeAccountIDs[.bluesky] == bluesky.id)
    #expect(registry.activeAccountIDs[.mastodon] == nil)
  }

  @Test
  func activeAccountsReportsAtMostOneIdentityPerNetwork() {
    let registry = SocialSessionRegistry(accounts: [
      socialAccount(.mastodon, "one"),
      socialAccount(.mastodon, "two"),
      socialAccount(.bluesky, "one"),
    ])

    let active = registry.activeAccounts

    #expect(active.count == 2)
    #expect(Set(active.map(\.id.network)) == [.mastodon, .bluesky])
  }
}

private func socialAccount(_ network: SocialNetwork, _ id: String) -> SocialAccount {
  SocialAccount(
    id: SocialAccountID(network: network, rawValue: id),
    displayName: id,
    handle: "\(id).example"
  )
}

/// Minimal `SocialClient` used to exercise registry bookkeeping; the transport
/// behavior of each network is covered by its own package's tests.
private struct StubSocialClient: SocialClient {
  let account: SocialAccount
  var configuration = SocialClientConfiguration(
    capabilities: .dailyClient,
    limits: SocialLimits(maximumTextLength: 300, maximumImageCount: 4)
  )

  func homeTimeline(cursor: SocialCursor?, limit: Int) async throws -> SocialPage<SocialPost> {
    SocialPage(elements: [])
  }

  func thread(containing postID: SocialPostID) async throws -> [SocialPost] { [] }

  func profile(id: SocialProfileID) async throws -> SocialProfile {
    SocialProfile(id: id, displayName: account.displayName, handle: account.handle)
  }

  func posts(by profileID: SocialProfileID, cursor: SocialCursor?, limit: Int) async throws -> SocialPage<SocialPost> {
    SocialPage(elements: [])
  }

  func publish(_ draft: SocialPostDraft, idempotencyKey: String) async throws -> SocialPost {
    SocialPost(
      id: SocialPostID(network: account.id.network, rawValue: idempotencyKey),
      author: SocialProfile(
        id: SocialProfileID(network: account.id.network, rawValue: account.id.rawValue),
        displayName: account.displayName,
        handle: account.handle
      ),
      text: draft.text,
      createdAt: Date(timeIntervalSince1970: 0),
      sourceAccountID: account.id
    )
  }

  func set(_ interaction: SocialInteraction, enabled: Bool, for post: SocialPost) async throws {}
  func set(_ relationship: SocialProfileRelationship, enabled: Bool, for profile: SocialProfile) async throws {}

  func search(query: String, scopes: Set<SocialSearchScope>, limit: Int) async throws -> SocialSearchResults {
    SocialSearchResults()
  }

  func notifications(cursor: SocialCursor?, limit: Int) async throws -> SocialPage<SocialNotification> {
    SocialPage(elements: [])
  }

  func markNotificationsRead(through notificationID: String?) async throws {}
  func report(profile: SocialProfile, post: SocialPost?, reason: String) async throws {}
}
