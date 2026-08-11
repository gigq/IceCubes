import AuthenticationServices
import BlueskyClient
import DesignSystem
import Env
import Models
import SocialCore
import SwiftUI

@MainActor
public struct BlueskyAddAccountView: View {
  @Environment(\.webAuthenticationSession) private var webAuthenticationSession
  @Environment(\.dismiss) private var dismiss
  @Environment(AppAccountsManager.self) private var appAccounts
  @Environment(Theme.self) private var theme

  @State private var handle = ""
  @State private var isSigningIn = false
  @State private var errorMessage: String?
  @FocusState private var isHandleFocused: Bool

  private let onBack: (() -> Void)?

  public init(onBack: (() -> Void)? = nil) {
    self.onBack = onBack
  }

  public var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("handle.example.com", text: $handle)
            .textContentType(.username)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($isHandleFocused)
            .submitLabel(.continue)
            .onSubmit { startSignIn() }
        } header: {
          Text("Bluesky handle")
        } footer: {
          Text("Ice Cubes discovers your account provider and signs in using AT Protocol OAuth. Your password is never shared with the app.")
        }
        #if !os(visionOS)
          .listRowBackground(theme.primaryBackgroundColor)
        #endif

        if let errorMessage {
          Section {
            Text(errorMessage)
              .foregroundStyle(.red)
          }
          #if !os(visionOS)
            .listRowBackground(theme.primaryBackgroundColor)
          #endif
        }

        Section {
          Button {
            startSignIn()
          } label: {
            HStack {
              Spacer()
              if isSigningIn {
                ProgressView()
              } else {
                Text("Continue")
                  .font(.headline)
              }
              Spacer()
            }
            .frame(minHeight: 44)
          }
          .disabled(isSigningIn || sanitizedHandle.isEmpty)
        }
        .listRowInsets(.init())
        .listRowBackground(Color.clear)
      }
      .formStyle(.grouped)
      .navigationTitle("Add Bluesky Account")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          if let onBack {
            Button("Back", systemImage: "chevron.backward", action: onBack)
          } else {
            Button("Cancel") { dismiss() }
          }
        }
      }
      #if !os(visionOS)
        .scrollContentBackground(.hidden)
        .background(theme.secondaryBackgroundColor)
      #endif
      .onAppear { isHandleFocused = true }
    }
  }

  private var sanitizedHandle: String {
    let value = handle.trimmingCharacters(in: .whitespacesAndNewlines)
    return String(value.hasPrefix("@") ? value.dropFirst() : value[...])
  }

  private func startSignIn() {
    guard !isSigningIn, !sanitizedHandle.isEmpty else { return }
    isSigningIn = true
    errorMessage = nil
    let handle = sanitizedHandle
    Task {
      do {
        let store = KeychainBlueskyCredentialStore.shared
        let oauth = BlueskyOAuthService(store: store)
        let authorization = try await oauth.prepareAuthorization(handle: handle)
        let callbackURL = try await webAuthenticationSession.authenticate(
          using: authorization.url,
          callbackURLScheme: AppInfo.blueskyCallbackScheme
        )
        let session = try await oauth.completeAuthorization(callbackURL: callbackURL)
        let socialAccount = SocialAccount(
          id: SocialAccountID(network: .bluesky, rawValue: session.did),
          profileID: SocialProfileID(network: .bluesky, rawValue: session.did),
          displayName: session.handle,
          handle: session.handle,
          serviceURL: session.pdsURL
        )
        let transport = BlueskyXRPCTransport(
          credentialReference: session.credentialReference,
          store: store,
          oauthService: oauth
        )
        let client = BlueskySocialClient(account: socialAccount, transport: transport)
        let profile = try await client.profile(
          id: SocialProfileID(network: .bluesky, rawValue: session.did)
        )
        appAccounts.add(
          account: AppAccount(
            network: .bluesky,
            server: session.pdsURL.absoluteString,
            accountName: profile.handle,
            credentialReference: session.credentialReference
          )
        )
        isSigningIn = false
        dismiss()
      } catch is CancellationError {
        isSigningIn = false
      } catch {
        isSigningIn = false
        errorMessage = "Unable to sign in to Bluesky. Check the handle and try again."
      }
    }
  }
}
