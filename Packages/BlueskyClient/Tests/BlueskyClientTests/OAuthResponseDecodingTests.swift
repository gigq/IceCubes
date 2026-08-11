import Foundation
import Testing
@testable import BlueskyClient

struct OAuthResponseDecodingTests {
  @Test
  func decodesPushedAuthorizationResponse() throws {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase

    let response = try decoder.decode(
      PushedAuthorizationResponse.self,
      from: Data(#"{"request_uri":"urn:example:request","expires_in":60}"#.utf8)
    )

    #expect(response.requestUri == "urn:example:request")
    #expect(response.expiresIn == 60)
  }
}
