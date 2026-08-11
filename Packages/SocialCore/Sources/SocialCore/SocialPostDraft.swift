import Foundation

public struct SocialDraftImage: Codable, Hashable, Sendable, Identifiable {
  public let id: UUID
  public var data: Data
  public var alternativeText: String?
  public var mimeType: String

  public init(
    id: UUID = UUID(),
    data: Data,
    alternativeText: String? = nil,
    mimeType: String
  ) {
    self.id = id
    self.data = data
    self.alternativeText = alternativeText
    self.mimeType = mimeType
  }
}

public struct SocialPostDraft: Codable, Hashable, Sendable {
  public var text: String
  public var images: [SocialDraftImage]
  public var languages: [String]
  public var contentWarning: String?
  public var visibility: String?
  public var replyTo: SocialPostID?
  public var replyToVersion: String?
  public var replyRoot: SocialPostID?
  public var replyRootVersion: String?
  public var quoteOf: SocialPostID?
  public var quoteVersion: String?

  public init(
    text: String = "",
    images: [SocialDraftImage] = [],
    languages: [String] = [],
    contentWarning: String? = nil,
    visibility: String? = nil,
    replyTo: SocialPostID? = nil,
    replyToVersion: String? = nil,
    replyRoot: SocialPostID? = nil,
    replyRootVersion: String? = nil,
    quoteOf: SocialPostID? = nil,
    quoteVersion: String? = nil
  ) {
    self.text = text
    self.images = images
    self.languages = languages
    self.contentWarning = contentWarning
    self.visibility = visibility
    self.replyTo = replyTo
    self.replyToVersion = replyToVersion
    self.replyRoot = replyRoot
    self.replyRootVersion = replyRootVersion
    self.quoteOf = quoteOf
    self.quoteVersion = quoteVersion
  }
}

public struct SocialPostDestination: Codable, Hashable, Sendable, Identifiable {
  public var accountID: SocialAccountID
  public var configuration: SocialClientConfiguration

  public var id: SocialAccountID { accountID }

  public init(accountID: SocialAccountID, configuration: SocialClientConfiguration) {
    self.accountID = accountID
    self.configuration = configuration
  }
}

public enum SocialDraftValidationIssue: Codable, Equatable, Sendable {
  case noDestination
  case empty
  case textTooLong(maximum: Int)
  case tooManyImages(maximum: Int)
  case imageTooLarge(maximumBytes: Int)
  case unsupportedReplyDestination
  case unsupportedQuoteDestination
  case networkSpecificFieldsRequireSingleDestination
}

public struct SocialComposerPolicy: Sendable {
  public init() {}

  public func issues(
    for draft: SocialPostDraft,
    destinations: [SocialPostDestination]
  ) -> [SocialDraftValidationIssue] {
    guard !destinations.isEmpty else { return [.noDestination] }

    var issues: [SocialDraftValidationIssue] = []
    if draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.images.isEmpty {
      issues.append(.empty)
    }

    let maximumTextLength = destinations.map(\.configuration.limits.maximumTextLength).min() ?? 0
    if draft.text.count > maximumTextLength {
      issues.append(.textTooLong(maximum: maximumTextLength))
    }

    let maximumImageCount = destinations.map(\.configuration.limits.maximumImageCount).min() ?? 0
    if draft.images.count > maximumImageCount {
      issues.append(.tooManyImages(maximum: maximumImageCount))
    }

    if let maximumImageBytes = destinations.compactMap(\.configuration.limits.maximumImageBytes).min(),
      draft.images.contains(where: { $0.data.count > maximumImageBytes })
    {
      issues.append(.imageTooLarge(maximumBytes: maximumImageBytes))
    }

    let networks = Set(destinations.map(\.accountID.network))
    if let replyTo = draft.replyTo, networks != Set([replyTo.network]) {
      issues.append(.unsupportedReplyDestination)
    }
    if let quoteOf = draft.quoteOf, networks != Set([quoteOf.network]) {
      issues.append(.unsupportedQuoteDestination)
    }
    if destinations.count > 1 && (draft.contentWarning != nil || draft.visibility != nil) {
      issues.append(.networkSpecificFieldsRequireSingleDestination)
    }
    return issues
  }
}

public enum SocialPublishOutcome: Codable, Hashable, Sendable {
  case success(SocialPost)
  case failure(message: String, idempotencyKey: String)
}

public struct SocialPublishResult: Codable, Hashable, Sendable {
  public var outcomes: [SocialAccountID: SocialPublishOutcome]

  public init(outcomes: [SocialAccountID: SocialPublishOutcome]) {
    self.outcomes = outcomes
  }

  public var failedAccountIDs: Set<SocialAccountID> {
    Set(outcomes.compactMap { accountID, outcome in
      if case .failure = outcome { accountID } else { nil }
    })
  }
}
