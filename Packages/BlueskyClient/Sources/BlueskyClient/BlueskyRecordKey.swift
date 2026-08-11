import CryptoKit
import Foundation

enum BlueskyRecordKey {
  private static let alphabet = Array("234567abcdefghijklmnopqrstuvwxyz")

  static func idempotentTID(for idempotencyKey: String) -> String {
    let digest = SHA256.hash(data: Data(idempotencyKey.utf8))
    var value: UInt64 = 0
    for byte in digest.prefix(8) {
      value = (value << 8) | UInt64(byte)
    }
    value &= UInt64.max >> 1

    var characters = Array(repeating: Character("2"), count: 13)
    for index in characters.indices.reversed() {
      characters[index] = alphabet[Int(value & 31)]
      value >>= 5
    }
    return String(characters)
  }
}
