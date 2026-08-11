import Testing
@testable import BlueskyClient

struct BlueskyRecordKeyTests {
  @Test
  func createsStableValidTID() {
    let first = BlueskyRecordKey.idempotentTID(for: "request-1")
    let retry = BlueskyRecordKey.idempotentTID(for: "request-1")
    let second = BlueskyRecordKey.idempotentTID(for: "request-2")

    #expect(first == retry)
    #expect(first != second)
    #expect(first.count == 13)
    #expect(first.first.map { "234567abcdefghij".contains($0) } == true)
    #expect(first.allSatisfy { "234567abcdefghijklmnopqrstuvwxyz".contains($0) })
  }
}
