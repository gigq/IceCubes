import Combine
import BlueskyClient
import Env
import Models
import NetworkClient
import Observation
import SocialCore
import SwiftUI

@MainActor
@Observable public class AppAccountsManager {
  @AppStorage("latestCurrentAccountKey", store: UserPreferences.sharedDefault)
  public static var latestCurrentAccountKey: String = ""

  public var currentAccount: AppAccount {
    didSet {
      Self.latestCurrentAccountKey = currentAccount.id
      currentClient = .init(
        server: currentAccount.server,
        oauthToken: currentAccount.oauthToken)
      Task { await refreshSocialSessions() }
    }
  }

  public var availableAccounts: [AppAccount]
  public var currentClient: MastodonClient
  public let socialSessions = SocialSessionRegistry()

  public var pushAccounts: [PushAccount] {
    availableAccounts.filter { $0.network == .mastodon && $0.oauthToken != nil }
      .map { .init(server: $0.server, token: $0.oauthToken!, accountName: $0.accountName) }
  }

  public var accountsByNetwork: [SocialNetwork: [AppAccount]] {
    Dictionary(grouping: availableAccounts, by: \.network)
  }

  public var activeBlueskyAccount: AppAccount? {
    let activeID = UserPreferences.sharedDefault?.string(forKey: "activeBlueskyAccountID")
    return availableAccounts.first { $0.network == .bluesky && $0.id == activeID }
      ?? availableAccounts.first { $0.network == .bluesky }
  }

  public var activeAccountIDs: [SocialNetwork: String] {
    var result: [SocialNetwork: String] = [:]
    result[.mastodon] = currentAccount.id
    if let blueskyID = UserPreferences.sharedDefault?.string(forKey: "activeBlueskyAccountID"),
      availableAccounts.contains(where: { $0.id == blueskyID })
    {
      result[.bluesky] = blueskyID
    } else if let bluesky = availableAccounts.first(where: { $0.network == .bluesky }) {
      result[.bluesky] = bluesky.id
    }
    return result
  }

  public static var shared = AppAccountsManager()

  init() {
    var defaultAccount = AppAccount(
      server: AppInfo.defaultServer, accountName: nil, oauthToken: nil)
    let keychainAccounts = AppAccount.retrieveAll()
    let mastodonAccounts = keychainAccounts.filter { $0.network == .mastodon }
    availableAccounts = keychainAccounts
    if let currentAccount = mastodonAccounts.first(where: { $0.id == Self.latestCurrentAccountKey })
    {
      defaultAccount = currentAccount
    } else {
      defaultAccount = mastodonAccounts.last ?? defaultAccount
    }
    currentAccount = defaultAccount
    currentClient = .init(server: defaultAccount.server, oauthToken: defaultAccount.oauthToken)
    Task { await refreshSocialSessions() }
  }

  public func add(account: AppAccount) {
    do {
      try account.save()
      if let index = availableAccounts.firstIndex(where: { $0.id == account.id }) {
        availableAccounts[index] = account
      } else {
        availableAccounts.append(account)
      }
      if account.network == .mastodon {
        currentAccount = account
      } else {
        UserPreferences.sharedDefault?.set(account.id, forKey: "activeBlueskyAccountID")
      }
      Task { await refreshSocialSessions() }
    } catch {}
  }

  public func delete(account: AppAccount) {
    availableAccounts.removeAll(where: { $0.id == account.id })
    socialSessions.remove(account.socialAccountID)
    account.delete()
    if account.network == .bluesky, let reference = account.credentialReference {
      Task {
        try? await KeychainBlueskyCredentialStore.shared.deleteSession(reference: reference)
        try? await KeychainBlueskyCredentialStore.shared.deletePrivateKey(reference: reference)
      }
    }
    if account.network == .bluesky {
      if UserPreferences.sharedDefault?.string(forKey: "activeBlueskyAccountID") == account.id {
        UserPreferences.sharedDefault?.set(
          availableAccounts.first(where: { $0.network == .bluesky })?.id,
          forKey: "activeBlueskyAccountID"
        )
      }
    } else if currentAccount.id == account.id {
      currentAccount =
        availableAccounts.first(where: { $0.network == .mastodon })
        ?? AppAccount(
          server: AppInfo.defaultServer,
          accountName: nil,
          oauthToken: nil)
    }
  }

  public func select(account: AppAccount) {
    switch account.network {
    case .mastodon:
      currentAccount = account
    case .bluesky:
      UserPreferences.sharedDefault?.set(account.id, forKey: "activeBlueskyAccountID")
    }
    socialSessions.select(account.socialAccountID)
  }

  public func refreshSocialSessions() async {
    for appAccount in availableAccounts {
      switch appAccount.network {
      case .mastodon:
        let mastodonClient = appAccount.id == currentAccount.id
          ? currentClient
          : MastodonClient(server: appAccount.server, oauthToken: appAccount.oauthToken)
        socialSessions.register(
          MastodonSocialClient(appAccount: appAccount, client: mastodonClient)
        )
      case .bluesky:
        guard let reference = appAccount.credentialReference,
          let session = try? await KeychainBlueskyCredentialStore.shared.session(reference: reference)
        else { continue }
        let account = SocialAccount(
          id: SocialAccountID(network: .bluesky, rawValue: session.did),
          profileID: SocialProfileID(network: .bluesky, rawValue: session.did),
          displayName: appAccount.accountName ?? session.handle,
          handle: appAccount.accountName ?? session.handle,
          serviceURL: session.pdsURL
        )
        let oauth = BlueskyOAuthService(store: KeychainBlueskyCredentialStore.shared)
        let transport = BlueskyXRPCTransport(
          credentialReference: reference,
          store: KeychainBlueskyCredentialStore.shared,
          oauthService: oauth
        )
        socialSessions.register(BlueskySocialClient(account: account, transport: transport))
      }
    }

    for (network, appAccountID) in activeAccountIDs {
      guard let appAccount = availableAccounts.first(where: { $0.id == appAccountID }) else {
        continue
      }
      let socialID = appAccount.socialAccountID
      if socialID.network == network {
        socialSessions.select(socialID)
      }
    }
  }
}
