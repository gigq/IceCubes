import Observation
import SocialCore
import SwiftUI

@MainActor
@Observable
final class UnifiedProfileViewModel {
  private(set) var profile: SocialProfile
  private(set) var posts: [SocialPost] = []
  private(set) var nextCursor: SocialCursor?
  private(set) var isLoading = false
  private(set) var isLoadingMore = false
  private(set) var isUpdatingRelationship = false
  private(set) var errorMessage: LocalizedStringResource?
  private(set) var relationshipErrorMessage: LocalizedStringResource?

  init(profile: SocialProfile) {
    self.profile = profile
  }

  func load(client: any SocialClient) async {
    guard !isLoading else { return }
    isLoading = true
    errorMessage = nil
    relationshipErrorMessage = nil

    let profileTask = Task { try await client.profile(id: profile.id) }
    let postsTask = Task {
      try await client.posts(by: profile.id, cursor: nil, limit: 30)
    }
    var didFail = false

    do {
      profile = try await profileTask.value
    } catch {
      didFail = true
    }

    do {
      let page = try await postsTask.value
      posts = page.elements.filter { $0.moderation.visibility != .hide }
      nextCursor = page.nextCursor
    } catch {
      didFail = true
    }

    if didFail {
      errorMessage = "Unable to load all profile details. Try again."
    }
    isLoading = false
  }

  func loadMore(client: any SocialClient) async {
    guard let nextCursor, !isLoadingMore else { return }
    isLoadingMore = true
    do {
      let page = try await client.posts(
        by: profile.id,
        cursor: nextCursor,
        limit: 30
      )
      let existingIDs = Set(posts.map(\.id))
      posts.append(
        contentsOf: page.elements.filter {
          $0.moderation.visibility != .hide && !existingIDs.contains($0.id)
        }
      )
      self.nextCursor = page.nextCursor
    } catch {
      errorMessage = "Unable to load more posts. Try again."
    }
    isLoadingMore = false
  }

  func setRelationship(
    _ relationship: SocialProfileRelationship,
    enabled: Bool,
    client: any SocialClient
  ) async {
    guard !isUpdatingRelationship else { return }
    isUpdatingRelationship = true
    relationshipErrorMessage = nil

    do {
      try await client.set(relationship, enabled: enabled, for: profile)
      updateLocalRelationship(relationship, enabled: enabled)
      do {
        profile = try await client.profile(id: profile.id)
      } catch {
        relationshipErrorMessage =
          "The relationship changed, but its current status could not be refreshed. Retry before changing it again."
      }
    } catch {
      relationshipErrorMessage = "The relationship could not be changed. Try again."
    }

    isUpdatingRelationship = false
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
        posts[index].likeCount += enabled ? 1 : -1
      case .repost:
        posts[index].viewer.isReposted = enabled
        posts[index].repostCount += enabled ? 1 : -1
      case .bookmark:
        posts[index].viewer.isBookmarked = enabled
      }
    } catch {
      errorMessage = "The post action could not be completed. Try again."
    }
  }

  func showUnavailableAccount() {
    errorMessage = "This profile needs an active account on the same network."
  }

  private func updateLocalRelationship(
    _ relationship: SocialProfileRelationship,
    enabled: Bool
  ) {
    switch relationship {
    case .follow:
      profile.viewer.isFollowing = enabled
    case .mute:
      profile.viewer.isMuted = enabled
    case .block:
      profile.viewer.isBlocked = enabled
    }
  }
}

@MainActor
public struct UnifiedProfileView: View {
  @Environment(AppAccountsManager.self) private var accounts

  private let sourceAccountID: SocialAccountID?
  @State private var model: UnifiedProfileViewModel
  @State private var composerPost: SocialPost?
  @State private var isQuoting = false
  @State private var isComposerPresented = false
  @State private var profileDestination: UnifiedProfileDestination?
  @State private var conversationDestination: UnifiedConversationDestination?

  public init(
    profile: SocialProfile,
    sourceAccountID: SocialAccountID? = nil
  ) {
    self.sourceAccountID = sourceAccountID
    _model = State(initialValue: UnifiedProfileViewModel(profile: profile))
  }

  public var body: some View {
    List {
      UnifiedProfileHeader(
        profile: model.profile,
        isOwnProfile: client?.account.profileID == model.profile.id,
        isUpdatingRelationship: model.isUpdatingRelationship,
        relationshipControlsDisabled: model.relationshipErrorMessage != nil,
        onFollow: {
          updateRelationship(.follow, enabled: !model.profile.viewer.isFollowing)
        },
        onMute: {
          updateRelationship(.mute, enabled: !model.profile.viewer.isMuted)
        },
        onBlock: {
          updateRelationship(.block, enabled: !model.profile.viewer.isBlocked)
        }
      )
      .listRowInsets(EdgeInsets())
      .listRowSeparator(.hidden)

      if let message = model.relationshipErrorMessage {
        UnifiedProfileMessageRow(message: message) {
          Task { await reload() }
        }
      }

      if model.isLoading && model.posts.isEmpty {
        HStack {
          Spacer()
          ProgressView("Loading profile")
          Spacer()
        }
        .listRowSeparator(.hidden)
      } else if model.posts.isEmpty {
        UnifiedProfileEmptyPostsRow(
          message: model.errorMessage
            ?? "This profile has not published any posts."
        ) {
          Task { await reload() }
        }
      } else {
        if let message = model.errorMessage {
          UnifiedProfileMessageRow(message: message) {
            Task { await reload() }
          }
        }

        Section("Posts") {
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
                guard let client else { return }
                Task {
                  await model.setInteraction(
                    interaction,
                    enabled: enabled,
                    post: post,
                    client: client
                  )
                }
              }
            )
            .task {
              guard post.id == model.posts.last?.id, let client else { return }
              await model.loadMore(client: client)
            }
          }

          if model.isLoadingMore {
            HStack {
              Spacer()
              ProgressView()
                .accessibilityLabel("Loading more posts")
              Spacer()
            }
            .listRowSeparator(.hidden)
          }
        }
      }
    }
    .listStyle(.plain)
    .navigationTitle(model.profile.displayName)
    .navigationBarTitleDisplayMode(.inline)
    .task(id: model.profile.id) {
      await accounts.refreshSocialSessions()
      await reload()
    }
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

  private var client: (any SocialClient)? {
    if let sourceAccountID,
      let client = accounts.socialSessions.client(for: sourceAccountID)
    {
      return client
    }
    guard
      let activeAccountID = accounts.socialSessions.activeAccountIDs[model.profile.id.network]
    else {
      return nil
    }
    return accounts.socialSessions.client(for: activeAccountID)
  }

  private func reload() async {
    guard let client else {
      model.showUnavailableAccount()
      return
    }
    await model.load(client: client)
  }

  private func updateRelationship(
    _ relationship: SocialProfileRelationship,
    enabled: Bool
  ) {
    guard let client else {
      model.showUnavailableAccount()
      return
    }
    Task {
      await model.setRelationship(
        relationship,
        enabled: enabled,
        client: client
      )
    }
  }
}

private struct UnifiedProfileHeader: View {
  let profile: SocialProfile
  let isOwnProfile: Bool
  let isUpdatingRelationship: Bool
  let relationshipControlsDisabled: Bool
  let onFollow: () -> Void
  let onMute: () -> Void
  let onBlock: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      UnifiedProfileArtwork(
        bannerURL: profile.bannerURL,
        avatarURL: profile.avatarURL,
        displayName: profile.displayName
      )

      VStack(alignment: .leading, spacing: 14) {
        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(profile.displayName)
              .font(.title2.bold())
            NetworkBadge(network: profile.id.network)
          }
          Text("@\(profile.handle)")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .textSelection(.enabled)
        }

        if !isOwnProfile {
          UnifiedProfileRelationshipControls(
            profile: profile,
            isUpdating: isUpdatingRelationship,
            isDisabled: relationshipControlsDisabled,
            onFollow: onFollow,
            onMute: onMute,
            onBlock: onBlock
          )
        }

        UnifiedProfileStats(
          followerCount: profile.followerCount,
          followingCount: profile.followingCount,
          postCount: profile.postCount
        )

        if let biography = profile.biography, !biography.isEmpty {
          Text(biography)
            .font(.body)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .padding(.horizontal, 16)
      .padding(.bottom, 18)
    }
    .accessibilityElement(children: .contain)
  }
}

private struct UnifiedProfileRelationshipControls: View {
  let profile: SocialProfile
  let isUpdating: Bool
  let isDisabled: Bool
  let onFollow: () -> Void
  let onMute: () -> Void
  let onBlock: () -> Void

  var body: some View {
    HStack(spacing: 10) {
      Button(action: onFollow) {
        if isUpdating {
          ProgressView()
            .frame(minWidth: 72)
        } else {
          Text(profile.viewer.isFollowing ? "Following" : "Follow")
            .frame(minWidth: 72)
        }
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.large)

      Menu {
        Button(action: onMute) {
          Label(
            profile.viewer.isMuted ? "Unmute" : "Mute",
            systemImage: profile.viewer.isMuted ? "speaker.wave.2" : "speaker.slash"
          )
        }
        Button(role: profile.viewer.isBlocked ? nil : .destructive, action: onBlock) {
          Label(
            profile.viewer.isBlocked ? "Unblock" : "Block",
            systemImage: "hand.raised"
          )
        }
      } label: {
        Label("More profile actions", systemImage: "ellipsis")
          .labelStyle(.iconOnly)
          .frame(minWidth: 44, minHeight: 44)
      }
      .accessibilityLabel("More profile actions")
    }
    .disabled(isUpdating || isDisabled)
  }
}

private struct UnifiedProfileArtwork: View {
  let bannerURL: URL?
  let avatarURL: URL?
  let displayName: String

  var body: some View {
    ZStack(alignment: .bottomLeading) {
      if let bannerURL {
        AsyncImage(url: bannerURL) { image in
          image.resizable().scaledToFill()
        } placeholder: {
          Rectangle().fill(.secondary.opacity(0.12))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 136)
        .clipped()
        .accessibilityHidden(true)
      } else {
        Rectangle()
          .fill(.secondary.opacity(0.08))
          .frame(maxWidth: .infinity)
          .frame(height: 92)
          .accessibilityHidden(true)
      }

      AsyncImage(url: avatarURL) { image in
        image.resizable().scaledToFill()
      } placeholder: {
        Image(systemName: "person.crop.circle.fill")
          .resizable()
          .foregroundStyle(.secondary)
      }
      .frame(width: 88, height: 88)
      .background(.background, in: Circle())
      .clipShape(Circle())
      .overlay(Circle().stroke(.background, lineWidth: 4))
      .padding(.leading, 16)
      .offset(y: 28)
      .accessibilityHidden(true)
    }
    .padding(.bottom, 28)
    .accessibilityLabel("Profile images for \(displayName)")
  }
}

private struct UnifiedProfileStats: View {
  let followerCount: Int?
  let followingCount: Int?
  let postCount: Int?

  var body: some View {
    HStack(spacing: 20) {
      UnifiedProfileStat(value: postCount, label: "Posts")
      UnifiedProfileStat(value: followingCount, label: "Following")
      UnifiedProfileStat(value: followerCount, label: "Followers")
    }
  }
}

private struct UnifiedProfileStat: View {
  let value: Int?
  let label: LocalizedStringResource

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      if let value {
        Text(value, format: .number.notation(.compactName))
          .font(.headline)
      } else {
        Text("—")
          .font(.headline)
      }
      Text(label)
        .font(.caption)
        .foregroundStyle(.secondary)
    }
    .accessibilityElement(children: .combine)
  }
}

private struct UnifiedProfileMessageRow: View {
  let message: LocalizedStringResource
  let retry: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Label {
        Text(message)
      } icon: {
        Image(systemName: "exclamationmark.triangle")
      }
      .foregroundStyle(.secondary)
      Button("Retry", action: retry)
        .buttonStyle(.bordered)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .listRowSeparator(.hidden)
  }
}

private struct UnifiedProfileEmptyPostsRow: View {
  let message: LocalizedStringResource
  let retry: () -> Void

  var body: some View {
    ContentUnavailableView {
      Label("No Posts", systemImage: "rectangle.stack")
    } description: {
      Text(message)
    } actions: {
      Button("Retry", action: retry)
    }
    .listRowSeparator(.hidden)
  }
}
