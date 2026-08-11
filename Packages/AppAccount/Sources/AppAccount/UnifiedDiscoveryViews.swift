import Observation
import SocialCore
import SwiftUI

@MainActor
@Observable
private final class UnifiedSearchModel {
  var query = ""
  private(set) var results = SocialSearchResults()
  private(set) var isLoading = false
  private(set) var hasSearched = false
  var filter: UnifiedTimelineFilter = .all

  var posts: [SocialPost] {
    results.posts.filter { filter == .all || $0.id.network.rawValue == filter.rawValue }
  }

  var profiles: [SocialProfile] {
    results.profiles.filter { filter == .all || $0.id.network.rawValue == filter.rawValue }
  }

  func search(registry: SocialSessionRegistry) async {
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty else { return }
    isLoading = true
    hasSearched = true
    let clients = registry.activeAccounts.compactMap { registry.client(for: $0.id) }
    var posts: [SocialPost] = []
    var profiles: [SocialProfile] = []
    await withTaskGroup(of: SocialSearchResults?.self) { group in
      for client in clients {
        group.addTask {
          try? await client.search(query: query, scopes: [.posts, .people], limit: 20)
        }
      }
      for await result in group {
        guard let result else { continue }
        posts.append(contentsOf: result.posts)
        profiles.append(contentsOf: result.profiles)
      }
    }
    results = SocialSearchResults(
      posts: Array(Dictionary(grouping: posts, by: \.id).values.compactMap(\.first))
        .sorted { $0.createdAt > $1.createdAt },
      profiles: Array(Dictionary(grouping: profiles, by: \.id).values.compactMap(\.first))
    )
    isLoading = false
  }
}

@MainActor
public struct UnifiedSearchView: View {
  @Environment(AppAccountsManager.self) private var accounts
  @State private var model = UnifiedSearchModel()
  @State private var composerPost: SocialPost?
  @State private var isQuoting = false
  @State private var profileDestination: UnifiedProfileDestination?
  @State private var conversationDestination: UnifiedConversationDestination?

  public init() {}

  public var body: some View {
    List {
      Picker("Network", selection: $model.filter) {
        ForEach(UnifiedTimelineFilter.allCases) { filter in
          Text(filter.title).tag(filter)
        }
      }
      .pickerStyle(.segmented)

      if model.isLoading {
        HStack {
          Spacer()
          ProgressView()
          Spacer()
        }
      } else if model.hasSearched && model.posts.isEmpty && model.profiles.isEmpty {
        ContentUnavailableView.search(text: model.query)
          .listRowSeparator(.hidden)
      } else {
        if !model.profiles.isEmpty {
          Section("People") {
            ForEach(model.profiles) { profile in
              NavigationLink {
                UnifiedProfileView(profile: profile)
              } label: {
                HStack(spacing: 10) {
                  AsyncImage(url: profile.avatarURL) { image in
                    image.resizable().scaledToFill()
                  } placeholder: {
                    Image(systemName: "person.crop.circle.fill").foregroundStyle(.secondary)
                  }
                  .frame(width: 40, height: 40)
                  .clipShape(Circle())
                  .accessibilityHidden(true)
                  VStack(alignment: .leading) {
                    HStack {
                      Text(profile.displayName).font(.headline)
                      NetworkBadge(network: profile.id.network)
                    }
                    Text("@\(profile.handle)").font(.caption).foregroundStyle(.secondary)
                  }
                }
              }
              .accessibilityLabel(
                "\(profile.displayName), @\(profile.handle), \(profile.id.network.displayName)"
              )
            }
          }
        }
        if !model.posts.isEmpty {
          Section("Posts") {
            ForEach(model.posts) { post in
              UnifiedPostRow(
                post: post,
                onOpenProfile: { profileDestination = .init(post: post) },
                onOpenConversation: { conversationDestination = .init(post: post) },
                onReply: {
                  isQuoting = false
                  composerPost = post
                },
                onQuote: {
                  isQuoting = true
                  composerPost = post
                },
                onInteraction: { interaction, enabled in
                  Task {
                    try? await accounts.socialSessions.client(for: post.sourceAccountID)?
                      .set(interaction, enabled: enabled, for: post)
                  }
                }
              )
            }
          }
        }
      }
    }
    .navigationTitle("Search")
    .searchable(text: $model.query, prompt: "Search Mastodon and Bluesky")
    .onSubmit(of: .search) {
      Task {
        await accounts.refreshSocialSessions()
        await model.search(registry: accounts.socialSessions)
      }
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
    .sheet(item: $composerPost) { post in
      UnifiedComposerView(
        replyTo: isQuoting ? nil : post,
        quoteOf: isQuoting ? post : nil
      )
    }
  }
}

@MainActor
@Observable
private final class UnifiedNotificationsModel {
  private(set) var values: [SocialNotification] = []
  private(set) var isLoading = false
  private(set) var errorMessage: String?
  var filter: UnifiedTimelineFilter = .all
  let allowedKinds: Set<SocialNotificationKind>?

  init(allowedKinds: Set<SocialNotificationKind>? = nil) {
    self.allowedKinds = allowedKinds
  }

  var visibleValues: [SocialNotification] {
    values.filter { value in
      (filter == .all || value.network.rawValue == filter.rawValue)
        && (allowedKinds?.contains(value.kind) ?? true)
    }
  }

  func load(registry: SocialSessionRegistry) async {
    isLoading = true
    errorMessage = nil
    let clients = registry.activeAccounts.compactMap { registry.client(for: $0.id) }
    var loaded: [SocialNotification] = []
    await withTaskGroup(of: SocialPage<SocialNotification>?.self) { group in
      for client in clients {
        group.addTask { try? await client.notifications(cursor: nil, limit: 40) }
      }
      for await page in group {
        if let page { loaded.append(contentsOf: page.elements) }
      }
    }
    values = Array(Dictionary(grouping: loaded, by: \.id).values.compactMap(\.first))
      .sorted { $0.createdAt > $1.createdAt }
    if values.isEmpty, !clients.isEmpty {
      errorMessage = "No notifications could be loaded."
    }
    isLoading = false
  }
}

@MainActor
public struct UnifiedNotificationsView: View {
  @Environment(AppAccountsManager.self) private var accounts
  @State private var model = UnifiedNotificationsModel()

  public init(kinds: Set<SocialNotificationKind>? = nil) {
    _model = State(initialValue: UnifiedNotificationsModel(allowedKinds: kinds))
  }

  public var body: some View {
    Group {
      if model.isLoading && model.values.isEmpty {
        ProgressView("Loading notifications")
      } else if model.visibleValues.isEmpty {
        ContentUnavailableView {
          Label("No Notifications", systemImage: "bell.slash")
        } description: {
          Text(model.errorMessage ?? "You’re all caught up.")
        }
      } else {
        List {
          Picker("Network", selection: $model.filter) {
            ForEach(UnifiedTimelineFilter.allCases) { filter in
              Text(filter.title).tag(filter)
            }
          }
          .pickerStyle(.segmented)

          ForEach(model.visibleValues) { value in
            HStack(alignment: .top, spacing: 10) {
              Image(systemName: value.kind.symbolName)
                .frame(width: 28, height: 28)
                .foregroundStyle(value.network == .bluesky ? .blue : .purple)
              VStack(alignment: .leading, spacing: 4) {
                HStack {
                  Text(value.actor.displayName).font(.headline)
                  NetworkBadge(network: value.network)
                  Spacer()
                  Text(value.createdAt, style: .relative)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Text(value.kind.description)
                  .foregroundStyle(.secondary)
                if let post = value.post {
                  Text(post.text).lineLimit(3)
                }
              }
            }
            .padding(.vertical, 4)
          }
        }
        .listStyle(.plain)
        .refreshable { await reload() }
      }
    }
    .navigationTitle("Notifications")
    .task { await reload() }
  }

  private func reload() async {
    await accounts.refreshSocialSessions()
    await model.load(registry: accounts.socialSessions)
  }
}

extension SocialNotificationKind {
  fileprivate var description: String {
    switch self {
    case .mention: "mentioned you"
    case .reply: "replied to you"
    case .like: "liked your post"
    case .repost: "reposted your post"
    case .follow: "followed you"
    case .quote: "quoted your post"
    case .moderation: "sent a moderation notice"
    case .unknown: "sent a notification"
    }
  }

  fileprivate var symbolName: String {
    switch self {
    case .mention, .reply: "at"
    case .like: "heart.fill"
    case .repost: "arrow.2.squarepath"
    case .follow: "person.badge.plus"
    case .quote: "quote.bubble"
    case .moderation: "exclamationmark.shield"
    case .unknown: "bell"
    }
  }
}
