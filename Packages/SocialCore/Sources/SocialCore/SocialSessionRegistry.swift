import Foundation
import Observation

@MainActor
@Observable
public final class SocialSessionRegistry {
  public private(set) var accounts: [SocialAccount]
  public private(set) var activeAccountIDs: [SocialNetwork: SocialAccountID]

  @ObservationIgnored
  private var clients: [SocialAccountID: any SocialClient]

  public init(
    accounts: [SocialAccount] = [],
    activeAccountIDs: [SocialNetwork: SocialAccountID] = [:]
  ) {
    self.accounts = accounts
    self.activeAccountIDs = activeAccountIDs
    clients = [:]
    normalizeActiveAccounts()
  }

  public var activeAccounts: [SocialAccount] {
    SocialNetwork.allCases.compactMap { network in
      guard let accountID = activeAccountIDs[network] else { return nil }
      return accounts.first { $0.id == accountID }
    }
  }

  public func client(for accountID: SocialAccountID) -> (any SocialClient)? {
    clients[accountID]
  }

  public func register(_ client: any SocialClient) {
    clients[client.account.id] = client
    if let index = accounts.firstIndex(where: { $0.id == client.account.id }) {
      accounts[index] = client.account
    } else {
      accounts.append(client.account)
    }
    if activeAccountIDs[client.account.id.network] == nil {
      activeAccountIDs[client.account.id.network] = client.account.id
    }
  }

  public func select(_ accountID: SocialAccountID) {
    guard accounts.contains(where: { $0.id == accountID }) else { return }
    activeAccountIDs[accountID.network] = accountID
  }

  public func remove(_ accountID: SocialAccountID) {
    accounts.removeAll { $0.id == accountID }
    clients[accountID] = nil
    if activeAccountIDs[accountID.network] == accountID {
      activeAccountIDs[accountID.network] = accounts.first {
        $0.id.network == accountID.network
      }?.id
    }
  }

  private func normalizeActiveAccounts() {
    for network in SocialNetwork.allCases {
      let selected = activeAccountIDs[network]
      if selected == nil || !accounts.contains(where: { $0.id == selected }) {
        activeAccountIDs[network] = accounts.first { $0.id.network == network }?.id
      }
    }
  }
}

