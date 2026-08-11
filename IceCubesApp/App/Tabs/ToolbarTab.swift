import AppAccount
import DesignSystem
import Env
import SwiftUI

@MainActor
struct ToolbarTab: ToolbarContent {
  @Environment(\.isSecondaryColumn) private var isSecondaryColumn: Bool
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  @Environment(UserPreferences.self) private var userPreferences
  @Environment(AppAccountsManager.self) private var appAccounts

  @Binding var routerPath: RouterPath
  
  @Namespace private var transition

  var body: some ToolbarContent {
    if !isSecondaryColumn {
      if appAccounts.activeBlueskyAccount != nil {
        ToolbarItem(placement: .navigationBarTrailing) {
          Button {
            routerPath.presentedSheet = .unifiedComposer
          } label: {
            Image(systemName: "square.and.pencil")
              .accessibilityLabel("accessibility.tabs.timeline.new-post.label")
          }
          .tint(.label)
        }
      } else {
        statusEditorToolbarItem(
          routerPath: routerPath,
          visibility: userPreferences.postVisibility)
      }
      if #available(iOS 26.0, *) {
        ToolbarItem(placement: .navigationBarLeading) {
          AppAccountsSelectorView(
            transition: transition,
            routerPath: routerPath,
            avatarConfig: .embed)
            .offset(x: -12)
        }
        .matchedTransitionSource(id: CurrentAccount.shared.account?.id ?? "", in: transition)
        .sharedBackgroundVisibility(.hidden)
      } else {
        ToolbarItem(placement: .navigationBarLeading) {
          AppAccountsSelectorView(
            transition: transition,
            routerPath: routerPath,
            avatarConfig: .embed)
        }
      }
    }
    if UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass == .regular {
      if (!isSecondaryColumn && !userPreferences.showiPadSecondaryColumn) || isSecondaryColumn {
        SecondaryColumnToolbarItem()
      }
    }
  }
}
