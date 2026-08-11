import Testing
@testable import SocialCore

@MainActor
struct SocialSessionRegistryTests {
  @Test
  func maintainsOneActiveAccountPerNetwork() {
    let mastodonOne = socialAccount(.mastodon, "one")
    let mastodonTwo = socialAccount(.mastodon, "two")
    let bluesky = socialAccount(.bluesky, "one")
    let registry = SocialSessionRegistry(accounts: [mastodonOne, mastodonTwo, bluesky])

    #expect(registry.activeAccountIDs[.mastodon] == mastodonOne.id)
    #expect(registry.activeAccountIDs[.bluesky] == bluesky.id)

    registry.select(mastodonTwo.id)

    #expect(registry.activeAccountIDs[.mastodon] == mastodonTwo.id)
    #expect(registry.activeAccountIDs[.bluesky] == bluesky.id)
  }

  @Test
  func removingActiveAccountSelectsAnotherFromSameNetwork() {
    let mastodonOne = socialAccount(.mastodon, "one")
    let mastodonTwo = socialAccount(.mastodon, "two")
    let registry = SocialSessionRegistry(accounts: [mastodonOne, mastodonTwo])

    registry.remove(mastodonOne.id)

    #expect(registry.activeAccountIDs[.mastodon] == mastodonTwo.id)
  }
}

private func socialAccount(_ network: SocialNetwork, _ id: String) -> SocialAccount {
  SocialAccount(
    id: SocialAccountID(network: network, rawValue: id),
    displayName: id,
    handle: "\(id).example"
  )
}
