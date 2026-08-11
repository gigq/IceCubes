import Observation
import PhotosUI
import SocialCore
import SwiftUI
import UniformTypeIdentifiers

public enum UnifiedTimelineFilter: String, CaseIterable, Identifiable, Sendable {
  case all
  case mastodon
  case bluesky

  public var id: Self { self }

  var title: String {
    switch self {
    case .all: "All"
    case .mastodon: "Mastodon"
    case .bluesky: "Bluesky"
    }
  }
}

@MainActor
@Observable
final class UnifiedTimelineViewModel {
  private(set) var allPosts: [SocialPost] = []
  private(set) var isLoading = false
  private(set) var errorMessage: String?
  var filter: UnifiedTimelineFilter = .all

  var visiblePosts: [SocialPost] {
    allPosts.filter { post in
      post.moderation.visibility != .hide
        && (filter == .all || post.id.network.rawValue == filter.rawValue)
    }
  }

  func load(registry: SocialSessionRegistry) async {
    isLoading = true
    errorMessage = nil

    let sources = registry.activeAccounts.compactMap {
      account -> (SocialNetwork, any SocialClient)? in
      registry.client(for: account.id).map { (account.id.network, $0) }
    }
    var pages: [SocialNetwork: [SocialPost]] = [:]
    await withTaskGroup(of: (SocialNetwork, SocialPage<SocialPost>?).self) { group in
      for (network, client) in sources {
        group.addTask {
          do {
            return (network, try await client.homeTimeline(cursor: nil, limit: 40))
          } catch {
            #if DEBUG
              print("Unified timeline load failed for \(network): \(error)")
            #endif
            return (network, nil)
          }
        }
      }
      for await (network, page) in group {
        if let page { pages[network] = page.elements }
      }
    }

    let merger = ChronologicalTimelineMerger()
    allPosts = merger.merge(pages)
    if allPosts.isEmpty, !sources.isEmpty {
      errorMessage = "No posts could be loaded. Pull to refresh and try again."
    }
    isLoading = false
  }

  func setInteraction(
    _ interaction: SocialInteraction,
    enabled: Bool,
    post: SocialPost,
    registry: SocialSessionRegistry
  ) async {
    guard let client = registry.client(for: post.sourceAccountID) else { return }
    do {
      try await client.set(interaction, enabled: enabled, for: post)
      guard let index = allPosts.firstIndex(where: { $0.id == post.id }) else { return }
      switch interaction {
      case .like:
        allPosts[index].viewer.isLiked = enabled
        allPosts[index].likeCount += enabled ? 1 : -1
      case .repost:
        allPosts[index].viewer.isReposted = enabled
        allPosts[index].repostCount += enabled ? 1 : -1
      case .bookmark:
        allPosts[index].viewer.isBookmarked = enabled
      }
    } catch {
      errorMessage = "The action could not be completed on \(post.id.network.displayName)."
    }
  }
}

@MainActor
public struct UnifiedTimelineView: View {
  @Environment(AppAccountsManager.self) private var accounts
  @State private var model = UnifiedTimelineViewModel()
  @State private var composerPost: SocialPost?
  @State private var isQuoting = false
  @State private var isComposerPresented = false
  @State private var profileDestination: UnifiedProfileDestination?
  @State private var conversationDestination: UnifiedConversationDestination?

  public init() {}

  public var body: some View {
    Group {
      if model.isLoading && model.allPosts.isEmpty {
        ProgressView("Loading Mastodon and Bluesky")
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if model.visiblePosts.isEmpty {
        ContentUnavailableView {
          Label("No Posts", systemImage: "rectangle.stack")
        } description: {
          Text(model.errorMessage ?? "There are no posts for this network filter.")
        } actions: {
          Button("Reload") { Task { await reload() } }
        }
      } else {
        List {
          Section {
            Picker("Network", selection: $model.filter) {
              ForEach(UnifiedTimelineFilter.allCases) { filter in
                Text(filter.title).tag(filter)
              }
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
          }

          ForEach(model.visiblePosts) { post in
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
                Task {
                  await model.setInteraction(
                    interaction,
                    enabled: enabled,
                    post: post,
                    registry: accounts.socialSessions
                  )
                }
              }
            )
          }
        }
        .listStyle(.plain)
        .refreshable { await reload() }
      }
    }
    .navigationTitle("Home")
    .navigationBarTitleDisplayMode(.inline)
    .task { await reload() }
    .onChange(of: accounts.activeAccountIDs) { _, _ in
      Task { await reload() }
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

  private func reload() async {
    await accounts.refreshSocialSessions()
    await model.load(registry: accounts.socialSessions)
  }
}

struct UnifiedPostRow: View {
  let post: SocialPost
  let onOpenProfile: () -> Void
  let onOpenConversation: () -> Void
  let onReply: () -> Void
  let onQuote: () -> Void
  let onInteraction: (SocialInteraction, Bool) -> Void
  var showsConversationControl = true

  @State private var isWarningRevealed = false

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      UnifiedPostAuthorHeader(
        displayName: post.author.displayName,
        handle: post.author.handle,
        avatarURL: post.author.avatarURL,
        network: post.id.network,
        createdAt: post.createdAt,
        showsConversationControl: showsConversationControl,
        onOpenProfile: onOpenProfile,
        onOpenConversation: onOpenConversation
      )

      if post.moderation.visibility == .warn && !isWarningRevealed {
        Button {
          isWarningRevealed = true
        } label: {
          Label(post.moderation.reason ?? "Sensitive content — show post", systemImage: "eye")
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.bordered)
      } else {
        if showsConversationControl {
          Button(action: onOpenConversation) {
            UnifiedPostContent(post: post)
          }
          .buttonStyle(.plain)
          .accessibilityLabel("View conversation: \(post.text)")
          .accessibilityHint("Shows the full post and its replies")
        } else {
          UnifiedPostContent(post: post)
        }
      }

      HStack {
        Button(action: onReply) {
          Label("\(post.replyCount)", systemImage: "bubble.left")
        }
        .disabled(!post.viewer.canReply)
        Spacer()
        Button {
          onInteraction(.repost, !post.viewer.isReposted)
        } label: {
          Label("\(post.repostCount)", systemImage: "arrow.2.squarepath")
            .foregroundStyle(post.viewer.isReposted ? .green : .secondary)
        }
        Spacer()
        Button {
          onInteraction(.like, !post.viewer.isLiked)
        } label: {
          Label("\(post.likeCount)", systemImage: post.viewer.isLiked ? "heart.fill" : "heart")
            .foregroundStyle(post.viewer.isLiked ? .red : .secondary)
        }
        Spacer()
        Button(action: onQuote) {
          Image(systemName: "quote.bubble")
        }
        .disabled(!post.viewer.canQuote)
        Spacer()
        Button {
          onInteraction(.bookmark, !post.viewer.isBookmarked)
        } label: {
          Image(systemName: post.viewer.isBookmarked ? "bookmark.fill" : "bookmark")
            .foregroundStyle(.secondary)
        }
      }
      .font(.subheadline)
      .labelStyle(.titleAndIcon)
      .buttonStyle(.plain)
    }
    .padding(.vertical, 6)
  }
}

private struct UnifiedPostAuthorHeader: View {
  let displayName: String
  let handle: String
  let avatarURL: URL?
  let network: SocialNetwork
  let createdAt: Date
  let showsConversationControl: Bool
  let onOpenProfile: () -> Void
  let onOpenConversation: () -> Void

  var body: some View {
    HStack(alignment: .top, spacing: 6) {
      Button(action: onOpenProfile) {
        HStack(alignment: .top, spacing: 10) {
          AsyncImage(url: avatarURL) { image in
            image.resizable().scaledToFill()
          } placeholder: {
            Image(systemName: "person.crop.circle.fill")
              .resizable()
              .foregroundStyle(.secondary)
          }
          .frame(width: 42, height: 42)
          .clipShape(Circle())
          .accessibilityHidden(true)

          VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
              Text(displayName)
                .font(.headline)
                .lineLimit(1)
              NetworkBadge(network: network)
            }
            Text("@\(handle)")
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
      .accessibilityElement(children: .combine)
      .accessibilityLabel("View profile for \(displayName), @\(handle), \(network.displayName)")

      if showsConversationControl {
        Button(action: onOpenConversation) {
          HStack(spacing: 4) {
            Text(createdAt, style: .relative)
              .font(.caption)
              .foregroundStyle(.secondary)
            Image(systemName: "chevron.right")
              .font(.caption.weight(.semibold))
              .foregroundStyle(.tertiary)
          }
          .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("View post conversation")
        .accessibilityHint("Shows the full post and its replies")
      }
    }
    .frame(minHeight: 44)
  }
}

private struct UnifiedPostContent: View {
  let post: SocialPost

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      if let warning = post.contentWarning, !warning.isEmpty {
        Label(warning, systemImage: "exclamationmark.triangle")
          .font(.subheadline.weight(.semibold))
      }

      Text(post.text)
        .frame(maxWidth: .infinity, alignment: .leading)

      if let quote = post.quotedPost {
        VStack(alignment: .leading, spacing: 5) {
          HStack {
            Text(quote.author.displayName)
              .font(.subheadline.weight(.semibold))
            NetworkBadge(network: quote.id.network)
          }
          Text(quote.text)
            .font(.subheadline)
            .lineLimit(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Quoted post by \(quote.author.displayName): \(quote.text)")
      }

      if let image = post.attachments.first(where: {
        $0.kind == .image || $0.kind == .animatedImage
      }) {
        AsyncImage(url: image.previewURL ?? image.url) { image in
          image.resizable().scaledToFill()
        } placeholder: {
          ProgressView()
            .frame(maxWidth: .infinity, minHeight: 180)
        }
        .frame(maxWidth: .infinity, minHeight: 180, maxHeight: 320)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityLabel(image.alternativeText ?? "Post image")
      }
    }
    .contentShape(.rect)
  }
}

struct NetworkBadge: View {
  let network: SocialNetwork

  var body: some View {
    Label(network.displayName, systemImage: network.symbolName)
      .labelStyle(.iconOnly)
      .font(.caption.weight(.semibold))
      .foregroundStyle(network == .bluesky ? .blue : .purple)
      .accessibilityLabel(network.displayName)
  }
}

@MainActor
public struct UnifiedComposerView: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(AppAccountsManager.self) private var accounts

  private let replyTo: SocialPost?
  private let quoteOf: SocialPost?
  @State private var text = ""
  @State private var contentWarning = ""
  @State private var visibility = "public"
  @State private var selectedAccountIDs: Set<SocialAccountID> = []
  @State private var photoItems: [PhotosPickerItem] = []
  @State private var images: [SocialDraftImage] = []
  @State private var idempotencyKeys: [SocialAccountID: String] = [:]
  @State private var isPublishing = false
  @State private var errorMessage: String?

  public init(replyTo: SocialPost? = nil, quoteOf: SocialPost? = nil) {
    self.replyTo = replyTo
    self.quoteOf = quoteOf
  }

  public var body: some View {
    NavigationStack {
      Form {
        destinationsSection
        textSection
        mastodonOptionsSection
        imagesSection
        validationSection
        errorSection
      }
      .navigationTitle(replyTo != nil ? "Reply" : (quoteOf != nil ? "Quote" : "New Post"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Post") { publish() }
            .disabled(isPublishing || !validationIssues.isEmpty)
        }
      }
      .task {
        await accounts.refreshSocialSessions()
        let active = accounts.socialSessions.activeAccounts.map(\.id)
        if let source = replyTo ?? quoteOf {
          selectedAccountIDs = Set(active.filter { $0.network == source.id.network })
        } else {
          selectedAccountIDs = Set(active)
        }
      }
      .onChange(of: photoItems) { _, items in
        Task { await loadImages(items) }
      }
    }
  }

  private var destinationsSection: some View {
    Section("Post to") {
      ForEach(accounts.socialSessions.activeAccounts, id: \.id) { account in
        let isSelected = selectedAccountIDs.contains(account.id)
        Button(action: { toggle(account.id) }) {
          ComposerDestinationLabel(account: account, isSelected: isSelected)
        }
        .disabled(isDestinationDisabled(account.id))
      }
    }
  }

  private var textSection: some View {
    Section {
      TextEditor(text: $text)
        .frame(minHeight: 150)
    } footer: {
      Text(characterCountText)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .foregroundStyle(validationIssues.isEmpty ? Color.secondary : Color.red)
    }
  }

  @ViewBuilder
  private var mastodonOptionsSection: some View {
    if selectedNetworks == Set([SocialNetwork.mastodon]) {
      Section("Mastodon options") {
        TextField("Content warning (optional)", text: $contentWarning)
        Picker("Visibility", selection: $visibility) {
          Text("Public").tag("public")
          Text("Quiet public").tag("unlisted")
          Text("Followers").tag("private")
          Text("Mentioned people").tag("direct")
        }
      }
    }
  }

  private var imagesSection: some View {
    Section {
      PhotosPicker(
        selection: $photoItems,
        maxSelectionCount: maximumImageCount,
        matching: .images
      ) {
        Label(imagePickerTitle, systemImage: "photo.on.rectangle")
      }
      ForEach($images) { $image in
        TextField(
          "Image description (optional)",
          text: Binding(
            get: { image.alternativeText ?? "" },
            set: { image.alternativeText = $0.isEmpty ? nil : $0 }
          ))
      }
    } footer: {
      Text("Up to \(maximumImageCount) images. Descriptions are shared across selected networks.")
    }
  }

  @ViewBuilder
  private var validationSection: some View {
    let messages = validationIssues.compactMap(validationMessage)
    if !messages.isEmpty {
      Section {
        ForEach(messages, id: \.self) { message in
          Label(message, systemImage: "exclamationmark.triangle")
            .foregroundStyle(.red)
        }
      }
    }
  }

  @ViewBuilder
  private var errorSection: some View {
    if let errorMessage {
      Section {
        Text(errorMessage).foregroundStyle(.red)
      }
    }
  }

  private var imagePickerTitle: String {
    images.isEmpty ? "Add images" : "\(images.count) image(s) selected"
  }

  private var selectedDestinations: [SocialPostDestination] {
    selectedAccountIDs.compactMap { id in
      accounts.socialSessions.client(for: id).map {
        SocialPostDestination(accountID: id, configuration: $0.configuration)
      }
    }
  }

  private var selectedNetworks: Set<SocialNetwork> {
    Set(selectedAccountIDs.map(\.network))
  }

  private var maximumImageCount: Int {
    selectedDestinations.map(\.configuration.limits.maximumImageCount).min() ?? 4
  }

  private var draft: SocialPostDraft {
    SocialPostDraft(
      text: text,
      images: images,
      contentWarning: contentWarning.isEmpty ? nil : contentWarning,
      visibility: selectedNetworks == [.mastodon] ? visibility : nil,
      replyTo: replyTo?.id,
      replyToVersion: replyTo?.version,
      replyRoot: replyTo?.replyRoot ?? replyTo?.id,
      replyRootVersion: replyTo?.replyRootVersion ?? replyTo?.version,
      quoteOf: quoteOf?.id,
      quoteVersion: quoteOf?.version
    )
  }

  private var validationIssues: [SocialDraftValidationIssue] {
    SocialComposerPolicy().issues(for: draft, destinations: selectedDestinations)
  }

  private var characterCountText: String {
    let limit = selectedDestinations.map(\.configuration.limits.maximumTextLength).min() ?? 0
    return limit == 0 ? "\(text.count)" : "\(text.count) / \(limit)"
  }

  private func toggle(_ id: SocialAccountID) {
    guard replyTo == nil, quoteOf == nil else { return }
    if selectedAccountIDs.contains(id) {
      selectedAccountIDs.remove(id)
    } else {
      selectedAccountIDs.insert(id)
    }
  }

  private func isDestinationDisabled(_ id: SocialAccountID) -> Bool {
    guard let source = replyTo ?? quoteOf else { return false }
    return id.network != source.id.network
  }

  private func loadImages(_ items: [PhotosPickerItem]) async {
    var loaded: [SocialDraftImage] = []
    for item in items.prefix(maximumImageCount) {
      if let data = try? await item.loadTransferable(type: Data.self) {
        let mimeType =
          item.supportedContentTypes
          .first(where: { $0.conforms(to: .image) })?
          .preferredMIMEType ?? "image/jpeg"
        loaded.append(SocialDraftImage(data: data, mimeType: mimeType))
      }
    }
    images = loaded
  }

  private func publish() {
    guard !isPublishing, validationIssues.isEmpty else { return }
    isPublishing = true
    errorMessage = nil
    let draft = draft
    let clients = selectedAccountIDs.compactMap { id in
      accounts.socialSessions.client(for: id).map { client in
        let key = idempotencyKeys[id] ?? UUID().uuidString
        idempotencyKeys[id] = key
        return (id, client, key)
      }
    }
    Task {
      var failedIDs: Set<SocialAccountID> = []
      var successfulIDs: Set<SocialAccountID> = []
      await withTaskGroup(of: (SocialAccountID, Bool).self) { group in
        for (id, client, key) in clients {
          group.addTask {
            do {
              _ = try await client.publish(draft, idempotencyKey: key)
              return (id, true)
            } catch {
              #if DEBUG
                print("Unified composer publish failed for \(id.network): \(error)")
              #endif
              return (id, false)
            }
          }
        }
        for await (id, success) in group {
          if success {
            successfulIDs.insert(id)
          } else {
            failedIDs.insert(id)
          }
        }
      }
      isPublishing = false
      for id in successfulIDs {
        idempotencyKeys[id] = nil
      }
      if failedIDs.isEmpty {
        dismiss()
      } else {
        selectedAccountIDs = failedIDs
        let failures = failedIDs.map(\.network.displayName).sorted()
        errorMessage =
          "Posting failed on \(failures.joined(separator: " and ")). Successful destinations were removed; Post now retries only the failed destination."
      }
    }
  }

  private func validationMessage(_ issue: SocialDraftValidationIssue) -> String? {
    switch issue {
    case .noDestination:
      "Choose at least one destination."
    case .empty:
      nil
    case .textTooLong(let maximum):
      "Text must be \(maximum) characters or fewer."
    case .tooManyImages(let maximum):
      "Choose no more than \(maximum) images."
    case .imageTooLarge(let maximumBytes):
      "Each image must be under \(ByteCountFormatter.string(fromByteCount: Int64(maximumBytes), countStyle: .file))."
    case .unsupportedReplyDestination:
      "Replies can only be sent to the source network."
    case .unsupportedQuoteDestination:
      "Quotes can only be sent to the source network."
    case .networkSpecificFieldsRequireSingleDestination:
      "Network-specific options require one destination."
    }
  }
}

private struct ComposerDestinationLabel: View {
  let account: SocialAccount
  let isSelected: Bool

  var body: some View {
    HStack {
      NetworkBadge(network: account.id.network)
      VStack(alignment: .leading) {
        Text(account.displayName)
        Text("@\(account.handle)")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      Spacer()
      if isSelected {
        Image(systemName: "checkmark.circle.fill")
          .foregroundStyle(Color.accentColor)
      }
    }
  }
}

extension SocialNetwork {
  var displayName: String {
    switch self {
    case .mastodon: "Mastodon"
    case .bluesky: "Bluesky"
    }
  }

  var symbolName: String {
    switch self {
    case .mastodon: "person.2.wave.2"
    case .bluesky: "cloud"
    }
  }
}
