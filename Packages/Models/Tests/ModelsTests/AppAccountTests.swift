import Foundation
import SocialCore
import Testing

@testable import Models

@Test
func appAccountDecodesLegacyRecordAsMastodon() throws {
  let data = Data(
    #"{"server":"mastodon.social","accountName":"person@mastodon.social","oauthToken":null}"#.utf8
  )

  let account = try JSONDecoder().decode(AppAccount.self, from: data)

  #expect(account.network == .mastodon)
  #expect(account.id == "mastodon.social:anonymous")
}

@Test
func blueskyAccountUsesNetworkScopedCredentialIdentity() {
  let account = AppAccount(
    network: .bluesky,
    server: "https://pds.example.com",
    accountName: "person.example.com",
    credentialReference: "did:plc:example"
  )

  #expect(account.id == "bluesky:did:plc:example")
  #expect(account.oauthToken == nil)
}
