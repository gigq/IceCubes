import CryptoKit
import Foundation
import Testing
@testable import BlueskyClient

struct DPoPTests {
  @Test
  func proofContainsNormalizedMethodURLAndAccessTokenHash() throws {
    let key = DPoPKey()
    let proof = try key.proof(
      method: "get",
      url: URL(string: "https://pds.example/xrpc/test?cursor=secret")!,
      nonce: "nonce",
      accessToken: "access",
      now: Date(timeIntervalSince1970: 1_000),
      identifier: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    )
    let parts = proof.split(separator: ".")
    #expect(parts.count == 3)

    let decodedPayload = try decodeJSON(parts[1])
    let payload = try #require(decodedPayload)
    #expect(payload["htm"] as? String == "GET")
    #expect(payload["htu"] as? String == "https://pds.example/xrpc/test")
    #expect(payload["nonce"] as? String == "nonce")
    #expect(
      payload["ath"] as? String
        == Base64URL.encode(Data(SHA256.hash(data: Data("access".utf8))))
    )
  }

  @Test
  func keyRoundTripsWithoutChangingThumbprint() throws {
    let original = DPoPKey()
    let restored = try DPoPKey(rawRepresentation: original.rawRepresentation)
    #expect(restored.thumbprint == original.thumbprint)
  }
}

private func decodeJSON(_ value: Substring) throws -> [String: Any]? {
  var encoded = String(value).replacingOccurrences(of: "-", with: "+")
    .replacingOccurrences(of: "_", with: "/")
  encoded += String(repeating: "=", count: (4 - encoded.count % 4) % 4)
  guard let data = Data(base64Encoded: encoded) else { return nil }
  return try JSONSerialization.jsonObject(with: data) as? [String: Any]
}
