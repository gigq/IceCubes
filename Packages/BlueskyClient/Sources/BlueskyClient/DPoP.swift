import CryptoKit
import Foundation

enum Base64URL {
  static func encode(_ data: Data) -> String {
    data.base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }
}

public struct DPoPKey: Equatable, Sendable {
  private let key: P256.Signing.PrivateKey

  public init() {
    key = P256.Signing.PrivateKey()
  }

  public init(rawRepresentation: Data) throws {
    key = try P256.Signing.PrivateKey(rawRepresentation: rawRepresentation)
  }

  public var rawRepresentation: Data { key.rawRepresentation }

  public static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.rawRepresentation == rhs.rawRepresentation
  }

  public var thumbprint: String {
    Base64URL.encode(Data(SHA256.hash(data: Data(canonicalJWK.utf8))))
  }

  public func proof(
    method: String,
    url: URL,
    nonce: String? = nil,
    accessToken: String? = nil,
    now: Date = .now,
    identifier: UUID = UUID()
  ) throws -> String {
    let header: [String: Any] = [
      "alg": "ES256",
      "jwk": publicJWK,
      "typ": "dpop+jwt",
    ]
    var payload: [String: Any] = [
      "htm": method.uppercased(),
      "htu": normalizedHTU(url),
      "iat": Int(now.timeIntervalSince1970),
      "jti": identifier.uuidString.lowercased(),
    ]
    if let nonce { payload["nonce"] = nonce }
    if let accessToken {
      payload["ath"] = Base64URL.encode(Data(SHA256.hash(data: Data(accessToken.utf8))))
    }

    let encodedHeader = try encodeJSONObject(header)
    let encodedPayload = try encodeJSONObject(payload)
    let signingInput = "\(encodedHeader).\(encodedPayload)"
    let signature = try key.signature(for: Data(signingInput.utf8))
    return "\(signingInput).\(Base64URL.encode(signature.rawRepresentation))"
  }

  private var publicCoordinates: (x: String, y: String) {
    let representation = key.publicKey.x963Representation
    precondition(representation.count == 65 && representation.first == 0x04)
    return (
      Base64URL.encode(representation[1..<33]),
      Base64URL.encode(representation[33..<65])
    )
  }

  private var publicJWK: [String: String] {
    let coordinates = publicCoordinates
    return ["crv": "P-256", "kty": "EC", "x": coordinates.x, "y": coordinates.y]
  }

  private var canonicalJWK: String {
    let coordinates = publicCoordinates
    return "{\"crv\":\"P-256\",\"kty\":\"EC\",\"x\":\"\(coordinates.x)\",\"y\":\"\(coordinates.y)\"}"
  }

  private func encodeJSONObject(_ object: [String: Any]) throws -> String {
    let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    return Base64URL.encode(data)
  }

  private func normalizedHTU(_ url: URL) -> String {
    var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
    components?.query = nil
    components?.fragment = nil
    return components?.url?.absoluteString ?? url.absoluteString
  }
}
