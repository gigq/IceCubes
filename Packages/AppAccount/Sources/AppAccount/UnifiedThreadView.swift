import Observation
import SocialCore
import SwiftUI

@MainActor
@Observable
private final class UnifiedThreadViewModel {
  let focusedPostID: SocialPostID
  private(set) var posts: [SocialPost]
  private(set) var isLoading = false
  private(set) var errorMessage: LocalizedStringResource?

  init(post: SocialPost) {
    focusedPostID = post.id
    posts = [post]
  }

  func load(client: any SocialClient) async {
    guard !isLoading else { return }
    isLoading = true
    errorMessage = nil

    do {
      let values = try await client.thread(containing: focusedPostID)
      var seen = Set<SocialPostID>()
      let visibleValues = values.filter {
        $0.moderation.visibility != .hide && seen.insert($0.id).inserted
      }
      if visibleValues.contains(where: { $0.id == focusedPostID }) {
        posts = visibleValues
      } else if let focusedPost = posts.first(where: { $0.id == focusedPostID }) {
        posts = visibleValues + [focusedPost]
      }
    } catch {
      errorMessage = "Unable to load this conversation. Try again."
    }

    isLoading = false
  }

  func setInteraction(
    _ interaction: SocialInteraction,
    enabled: Bool,
    post: SocialPost,
    client: any SocialClient
  ) async {
    do {
      try await client.set(interaction, enabled: enabled, for: post)
      guard let index = posts.firstIndex(where: { $0.id == post.id }) else { return }
      switch interaction {
      case .like:
        posts[index].viewer.isLiked = enabled
        posts[index].likeCount = max(0, posts[index].likeCount + (enabled ? 1 : -1))
      case .repost:
        posts[index].viewer.isReposted = enabled
        posts[index].repostCount = max(0, posts[index].repostCount + (enabled ? 1 : -1))
      case .bookmark:
        posts[index].viewer.isBookmarked = enabled
      }
    } catch {
      errorMessage = "The post action could not be completed. Try again."
    }
  }

  func showUnavailableAccount() {
    errorMessage = "This conversation needs an active account on the same network."
  }
}

@MainActor
struct UnifiedThreadView: View {
  @Environment(AppAccountsManager.self) private var accounts

  private let sourceAccountID: SocialAccountID
  @State private var model: UnifiedThreadViewModel
  @State private var profileDestination: UnifiedProfileDestination?
  @State private var conversationDestination: UnifiedConversationDestination?
  @State private var composerPost: SocialPost?
  @State private var isQuoting = false
  @State private var isComposerPresented = false

  init(post: SocialPost) {
    sourceAccountID = post.sourceAccountID
    _model = State(initialValue: UnifiedThreadViewModel(post: post))
  }

  var body: some View {
    List {
      Section("Conversation") {
        ForEach(model.posts) { post in
          UnifiedPostRow(
            post: post,
            onOpenProfile: { profileDestination = .init(post: post) },
            onOpenConversation: { conversationDestination = .init(post: post) },
            onReply: {
              composerPost = post
              isQuoting = false
              isComposerPresented = true
            },
            onQuote: {
              composerPost = post
              isQuoting = true
              isComposerPresented = true
            },
            onInteraction: { interaction, enabled in
              guard let client = client(for: post) else { return }
              Task {
                await model.setInteraction(
                  interaction,
                  enabled: enabled,
                  post: post,
                  client: client
                )
              }
            },
            showsConversationControl: post.id != model.focusedPostID
          )
          .listRowBackground(
            post.id == model.focusedPostID ? Color.accentColor.opacity(0.08) : nil
          )
        }
      }

      if model.isLoading {
        HStack {
          Spacer()
          ProgressView("Loading replies")
          Spacer()
        }
        .listRowSeparator(.hidden)
      } else if model.posts.count == 1 && model.errorMessage == nil {
        ContentUnavailableView {
          Label("No Replies Yet", systemImage: "bubble.left")
        } description: {
          Text("This post does not have any replies yet.")
        }
        .listRowSeparator(.hidden)
      }

      if let errorMessage = model.errorMessage {
        Section {
          Text(errorMessage)
            .foregroundStyle(.secondary)
          Button("Retry") { Task { await reload() } }
        }
      }
    }
    .listStyle(.plain)
    .navigationTitle("Conversation")
    .navigationBarTitleDisplayMode(.inline)
    .task(id: model.focusedPostID) {
      await accounts.refreshSocialSessions()
      await reload()
    }
    .refreshable { await reload() }
    .navigationDestination(item: $profileDestination) { destination in
      UnifiedProfileView(
        profile: destination.post.author,
        sourceAccountID: destination.post.sourceAccountID
      )
    }
    .navigationDestination(item: $conversationDestination) { destination in
      UnifiedThreadView(post: destination.post)
    }
    .sheet(isPresented: $isComposerPresented) {
      UnifiedComposerView(
        replyTo: isQuoting ? nil : composerPost,
        quoteOf: isQuoting ? composerPost : nil
      )
    }
  }

  private var threadClient: (any SocialClient)? {
    if let client = accounts.socialSessions.client(for: sourceAccountID) {
      return client
    }
    guard
      let activeAccountID = accounts.socialSessions.activeAccountIDs[sourceAccountID.network]
    else {
      return nil
    }
    return accounts.socialSessions.client(for: activeAccountID)
  }

  private func client(for post: SocialPost) -> (any SocialClient)? {
    accounts.socialSessions.client(for: post.sourceAccountID) ?? threadClient
  }

  private func reload() async {
    guard let threadClient else {
      model.showUnavailableAccount()
      return
    }
    await model.load(client: threadClient)
  }
}
