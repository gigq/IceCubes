import Foundation
import Testing
@testable import BlueskyClient

struct OAuthCallbackTests {
  @Test
  func rejectsCallbackWithoutPendingState() async throws {
    let service = BlueskyOAuthService(store: InMemoryBlueskyCredentialStore()) { _ in
      Issue.record("No network request expected")
      throw URLError(.badURL)
    }

    await #expect(throws: BlueskyOAuthError.missingPendingAuthorization) {
      try await service.completeAuthorization(
        callbackURL: URL(string: "io.github.gigq:/oauth/callback?code=abc&state=missing")!
      )
    }
  }

  @Test
  func clientMetadataUsesStablePublicAndNativeURLs() {
    let metadata = BlueskyOAuthClientMetadata.gigq
    #expect(metadata.clientID.absoluteString == "https://gigq.github.io/IceCubes/oauth-client-metadata.json")
    #expect(metadata.redirectURIs == [URL(string: "io.github.gigq:/oauth/callback")!])
  }
}
