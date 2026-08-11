import DesignSystem
import Env
import Models
import SocialCore
import SwiftUI

@MainActor
public struct AppAccountsSelectorView: View {
  @Environment(UserPreferences.self) private var preferences
  @Environment(CurrentAccount.self) private var currentAccount
  @Environment(AppAccountsManager.self) private var appAccounts
  @Environment(Theme.self) private var theme

  var routerPath: RouterPath

  @State private var accountsViewModel: [AppAccountViewModel] = []
  @State private var isPresented: Bool = false

  private let accountCreationEnabled: Bool
  private let avatarConfig: AvatarView.FrameConfig

  private let transition: Namespace.ID

  private var showNotificationBadge: Bool {
    accountsViewModel
      .filter { $0.account?.id != currentAccount.account?.id }
      .compactMap(\.appAccount.oauthToken)
      .map { preferences.notificationsCount[$0] ?? 0 }
      .reduce(0, +) > 0
  }

  private var preferredHeight: CGFloat {
    var baseHeight: CGFloat = 360
    baseHeight += CGFloat(60 * appAccounts.availableAccounts.count)
    return baseHeight
  }

  public init(
    transition: Namespace.ID,
    routerPath: RouterPath,
    accountCreationEnabled: Bool = true,
    avatarConfig: AvatarView.FrameConfig? = nil
  ) {
    self.transition = transition
    self.routerPath = routerPath
    self.accountCreationEnabled = accountCreationEnabled
    self.avatarConfig = avatarConfig ?? .badge
  }

  public var body: some View {
    Button {
      isPresented.toggle()
      HapticManager.shared.fireHaptic(.buttonPress)
    } label: {
      AccountCenterLabel(
        mastodonAccount: currentAccount.account,
        blueskyAccount: appAccounts.activeBlueskyAccount,
        isLoadingMastodon: currentAccount.isLoadingAccount,
        avatarConfig: avatarConfig,
        showsBadge: !currentAccount.followRequests.isEmpty || showNotificationBadge,
        accountCreationEnabled: accountCreationEnabled
      )
        .contentShape(.circle)
    }
    .contextMenu {
      ForEach(accountsViewModel.sorted { $0.acct < $1.acct }, id: \.appAccount.id) {
        viewModel in
        Button {
          appAccounts.currentAccount = viewModel.appAccount
        } label: {
          if appAccounts.currentAccount.id == viewModel.appAccount.id {
            Label(viewModel.appAccount.server, systemImage: "checkmark.circle.fill")
              .foregroundStyle(.primary)
            Text(viewModel.acct)
          } else {
            Text(viewModel.appAccount.server)
            Text(viewModel.acct)
          }
        }
        .tint(.primary)
      }
      if let bluesky = appAccounts.activeBlueskyAccount {
        Button {
          appAccounts.select(account: bluesky)
        } label: {
          Label(bluesky.accountName ?? "Bluesky", systemImage: "cloud.sun")
          Text("Bluesky")
        }
      }
    }
    .sheet(
      isPresented: $isPresented,
      content: {
        if #available(iOS 26, *) {
          accountsView
            .presentationDetents([.height(preferredHeight), .large])
            .navigationTransition(
              .zoom(sourceID: CurrentAccount.shared.account?.id ?? "", in: transition)
            )
            .onAppear {
              refreshAccounts()
            }
        } else {
          accountsView.presentationDetents([.height(preferredHeight), .large])
            .presentationBackground(.ultraThinMaterial)
            .presentationCornerRadius(16)
            .onAppear {
              refreshAccounts()
            }
        }
      }
    )
    .onChange(of: currentAccount.account?.id) {
      refreshAccounts()
    }
    .onAppear {
      refreshAccounts()
    }
    .accessibilityRepresentation {
      Menu("accessibility.app-account.selector.accounts") {}
        .accessibilityHint("accessibility.app-account.selector.accounts.hint")
        .accessibilityRemoveTraits(.isButton)
    }
  }

  private var accountsView: some View {
    NavigationStack {
      List {
        Section("Mastodon") {
          ForEach(accountsViewModel.sorted { $0.acct < $1.acct }, id: \.appAccount.id) {
            viewModel in
            AppAccountView(viewModel: viewModel, isParentPresented: $isPresented)
          }
        }
        #if !os(visionOS)
          .listRowBackground(theme.secondaryBackgroundColor)
        #endif

        Section("Bluesky") {
          let accounts = appAccounts.accountsByNetwork[.bluesky] ?? []
          if accounts.isEmpty {
            Text("No Bluesky account")
              .foregroundStyle(.secondary)
          } else {
            ForEach(accounts) { account in
              BlueskyAccountRow(
                account: account,
                isSelected: appAccounts.activeBlueskyAccount?.id == account.id
              ) {
                appAccounts.select(account: account)
              }
            }
          }
        }
        #if !os(visionOS)
          .listRowBackground(theme.secondaryBackgroundColor)
        #endif

        Section {
          addAccountButton
            .foregroundStyle(theme.labelColor)
        }
        #if !os(visionOS)
          .listRowBackground(theme.secondaryBackgroundColor)
        #endif

        if accountCreationEnabled {
          Section {
            settingsButton
            aboutButton
            supportButton
          }
          #if os(visionOS)
            .foregroundStyle(theme.labelColor)
          #else
            .foregroundStyle(theme.labelColor)
            .listRowBackground(theme.secondaryBackgroundColor)
          #endif
        }
      }
      .listStyle(.insetGrouped)
      .scrollContentBackground(.hidden)
      .navigationTitle("settings.section.accounts")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .navigationBarTrailing) {
          if #available(iOS 26.0, *) {
            Button {
              isPresented.toggle()
            } label: {
              Text("action.done").bold()
            }
            .buttonStyle(.glass)
          } else {
            Button {
              isPresented.toggle()
            } label: {
              Text("action.done").bold()
            }
          }
        }
      }
      .environment(routerPath)
    }
  }

  private var addAccountButton: some View {
    Button {
      isPresented = false
      HapticManager.shared.fireHaptic(.buttonPress)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
        routerPath.presentedSheet = .addAccount
      }
    } label: {
      Label("app-account.button.add", systemImage: "person.badge.plus")
    }
  }

  private var settingsButton: some View {
    Button {
      isPresented = false
      HapticManager.shared.fireHaptic(.buttonPress)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
        routerPath.presentedSheet = .settings
      }
    } label: {
      Label("tab.settings", systemImage: "gear")
    }
  }

  private var supportButton: some View {
    Button {
      isPresented = false
      HapticManager.shared.fireHaptic(.buttonPress)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
        routerPath.presentedSheet = .support
      }
    } label: {
      Label("settings.app.support", systemImage: "wand.and.stars")
    }
  }

  private var aboutButton: some View {
    Button {
      isPresented = false
      HapticManager.shared.fireHaptic(.buttonPress)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
        routerPath.presentedSheet = .about
      }
    } label: {
      Label("settings.app.about", systemImage: "info.circle")
    }
  }

  private func refreshAccounts() {
    accountsViewModel = []
    for account in appAccounts.availableAccounts {
      guard account.network == .mastodon else { continue }
      let viewModel: AppAccountViewModel = .init(
        appAccount: account, isInSettings: false, showBadge: true)
      accountsViewModel.append(viewModel)
    }
  }
}

private struct AccountCenterLabel: View {
  let mastodonAccount: Account?
  let blueskyAccount: AppAccount?
  let isLoadingMastodon: Bool
  let avatarConfig: AvatarView.FrameConfig
  let showsBadge: Bool
  let accountCreationEnabled: Bool

  var body: some View {
    ZStack(alignment: .bottomTrailing) {
      if let mastodonAccount, !isLoadingMastodon {
        AvatarView(mastodonAccount.avatar, config: avatarConfig)
      } else {
        AvatarView(config: avatarConfig)
          .redacted(reason: .placeholder)
      }
      if blueskyAccount != nil {
        Image(systemName: "cloud.sun.fill")
          .font(.caption2)
          .foregroundStyle(.white)
          .frame(width: 18, height: 18)
          .background(.blue, in: Circle())
          .overlay(Circle().stroke(.background, lineWidth: 2))
          .offset(x: 4, y: 4)
          .accessibilityHidden(true)
      }
    }
    .allowsHitTesting(!isLoadingMastodon)
    .overlay(alignment: .topTrailing) {
      if showsBadge, accountCreationEnabled {
        Circle()
          .fill(Color.red)
          .frame(width: 9, height: 9)
      }
    }
    .accessibilityLabel("Account Center")
    .accessibilityValue(blueskyAccount == nil ? "Mastodon" : "Mastodon and Bluesky")
  }
}

private struct BlueskyAccountRow: View {
  let account: AppAccount
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 12) {
        Image(systemName: "cloud.sun.fill")
          .foregroundStyle(.white)
          .frame(width: 40, height: 40)
          .background(.blue, in: Circle())
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(account.accountName ?? "Bluesky account")
            .foregroundStyle(.primary)
          Text("Bluesky")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        Spacer()
        if isSelected {
          Image(systemName: "checkmark.circle.fill")
            .foregroundStyle(.white, .green)
            .accessibilityLabel("Selected")
        }
      }
      .frame(minHeight: 44)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }
}
