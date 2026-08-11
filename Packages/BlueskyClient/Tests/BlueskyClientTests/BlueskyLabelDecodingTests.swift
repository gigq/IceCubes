import Foundation
import Testing
@testable import BlueskyClient

struct BlueskyLabelDecodingTests {
  @Test
  func decodesATProtocolLabelValue() throws {
    let label = try JSONDecoder().decode(
      BlueskyLabel.self,
      from: Data(#"{"src":"did:example:labeler","uri":"at://example/post","val":"sexual","ver":1}"#.utf8)
    )

    #expect(label.val == "sexual")
  }
}
