import AppAccount
import DesignSystem
import SwiftUI

@MainActor
struct AddAccountView: View {
  @Environment(Theme.self) private var theme
  @State private var selectedNetwork: SocialNetworkSelection?

  var body: some View {
    if let selectedNetwork {
      switch selectedNetwork {
      case .mastodon:
        MastodonAddAccountView(onBack: { self.selectedNetwork = nil })
      case .bluesky:
        BlueskyAddAccountView(onBack: { self.selectedNetwork = nil })
      }
    } else {
      SocialNetworkPicker(selection: $selectedNetwork)
    }
  }
}

private enum SocialNetworkSelection: String, Identifiable {
  case mastodon
  case bluesky

  var id: String { rawValue }
}

private struct SocialNetworkPicker: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(Theme.self) private var theme
  @Binding var selection: SocialNetworkSelection?

  var body: some View {
    NavigationStack {
      List {
        Section {
          NetworkChoiceRow(
            title: "Mastodon",
            subtitle: "Sign in to any Mastodon server",
            systemImage: "person.2.wave.2"
          ) {
            selection = .mastodon
          }
          NetworkChoiceRow(
            title: "Bluesky",
            subtitle: "Sign in with your handle using secure OAuth",
            systemImage: "cloud.sun"
          ) {
            selection = .bluesky
          }
        } header: {
          Text("Choose a network")
        } footer: {
          Text("You can keep one active account on each network and switch them independently.")
        }
        #if !os(visionOS)
          .listRowBackground(theme.primaryBackgroundColor)
        #endif
      }
      .navigationTitle("Add Account")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
      }
      #if !os(visionOS)
        .scrollContentBackground(.hidden)
        .background(theme.secondaryBackgroundColor)
      #endif
    }
  }
}

private struct NetworkChoiceRow: View {
  let title: LocalizedStringKey
  let subtitle: LocalizedStringKey
  let systemImage: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 12) {
        Image(systemName: systemImage)
          .font(.title2)
          .frame(width: 32)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(.headline)
          Text(subtitle)
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        Spacer()
        Image(systemName: "chevron.forward")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(.tertiary)
          .accessibilityHidden(true)
      }
      .contentShape(.rect)
      .frame(minHeight: 44)
    }
    .buttonStyle(.plain)
  }
}
