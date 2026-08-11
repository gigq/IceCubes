import Foundation
import SocialCore
import SwiftUI

public struct AppAccount: Codable, Identifiable, Hashable {
  public let network: SocialNetwork
  public let server: String
  public var accountName: String?
  public let oauthToken: OauthToken?
  public let credentialReference: String?

  public var key: String {
    switch network {
    case .mastodon:
      if let oauthToken {
        "\(server):\(oauthToken.createdAt)"
      } else {
        "\(server):anonymous"
      }
    case .bluesky:
      "bluesky:\(credentialReference ?? accountName ?? server)"
    }
  }

  public var id: String {
    key
  }

  public init(
    network: SocialNetwork = .mastodon,
    server: String,
    accountName: String?,
    oauthToken: OauthToken? = nil,
    credentialReference: String? = nil
  ) {
    self.network = network
    self.server = server
    self.accountName = accountName
    self.oauthToken = oauthToken
    self.credentialReference = credentialReference
  }

  private enum CodingKeys: String, CodingKey {
    case network
    case server
    case accountName
    case oauthToken
    case credentialReference
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    network = try container.decodeIfPresent(SocialNetwork.self, forKey: .network) ?? .mastodon
    server = try container.decode(String.self, forKey: .server)
    accountName = try container.decodeIfPresent(String.self, forKey: .accountName)
    oauthToken = try container.decodeIfPresent(OauthToken.self, forKey: .oauthToken)
    credentialReference = try container.decodeIfPresent(String.self, forKey: .credentialReference)
  }
}

extension AppAccount: Sendable {}
