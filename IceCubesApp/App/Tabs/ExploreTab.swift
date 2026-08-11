import AppAccount
import DesignSystem
import Env
import Explore
import Models
import NetworkClient
import SocialCore
import SwiftUI

@MainActor
struct ExploreTab: View {
  @Environment(Theme.self) private var theme
  @Environment(UserPreferences.self) private var preferences
  @Environment(CurrentAccount.self) private var currentAccount
  @Environment(MastodonClient.self) private var client
  @Environment(AppAccountsManager.self) private var appAccounts
  @State private var routerPath = RouterPath()

  var body: some View {
    NavigationStack(path: $routerPath.path) {
      Group {
        if appAccounts.availableAccounts.contains(where: { $0.network == .bluesky }) {
          UnifiedSearchView()
        } else {
          ExploreView()
        }
      }
        .withAppRouter()
        .withSheetDestinations(
          sheetDestinations: $routerPath.presentedSheet,
          routerPath: routerPath
        )
        .toolbar {
          ToolbarTab(routerPath: $routerPath)
        }
    }
    .withSafariRouter()
    .environment(routerPath)
    .onChange(of: client.id) {
      routerPath.path = []
    }
    .onAppear {
      routerPath.client = client
    }
  }
}
