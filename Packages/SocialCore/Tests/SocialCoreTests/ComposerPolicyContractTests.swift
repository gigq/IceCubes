import Foundation
import Testing

@testable import SocialCore

/// Contracts for the single unified composer that can target Mastodon,
/// Bluesky, or both from one sheet.
struct ComposerPolicyContractTests {
  private let policy = SocialComposerPolicy()

  @Test
  func acceptsAPlainPostToASingleDestination() {
    let issues = policy.issues(for: SocialPostDraft(text: "Hello"), destinations: [destination(.bluesky)])

    #expect(issues.isEmpty)
  }

  /// The whole point of merging the two Post buttons: one draft, both networks.
  @Test
  func acceptsOneDraftAimedAtBothNetworks() {
    let issues = policy.issues(
      for: SocialPostDraft(text: "Cross-posted"),
      destinations: [destination(.mastodon), destination(.bluesky)]
    )

    #expect(issues.isEmpty)
  }

  @Test
  func reportsOnlyMissingDestinationWhenNothingIsSelected() {
    let draft = SocialPostDraft(
      text: String(repeating: "a", count: 10_000),
      images: (0..<20).map { _ in SocialDraftImage(data: Data(repeating: 0, count: 999), mimeType: "image/png") }
    )

    // Deselecting every account must read as "pick a destination", not as a
    // pile of length and attachment errors about a draft going nowhere.
    #expect(policy.issues(for: draft, destinations: []) == [.noDestination])
  }

  @Test
  func rejectsAnEmptyDraftButAllowsAnImageOnlyPost() {
    #expect(policy.issues(for: SocialPostDraft(text: ""), destinations: [destination(.bluesky)]).contains(.empty))
    #expect(
      policy.issues(for: SocialPostDraft(text: "   \n\t "), destinations: [destination(.bluesky)]).contains(.empty)
    )

    let imageOnly = SocialPostDraft(
      text: "",
      images: [SocialDraftImage(data: Data(repeating: 0, count: 4), mimeType: "image/png")]
    )
    #expect(!policy.issues(for: imageOnly, destinations: [destination(.bluesky)]).contains(.empty))
  }

  @Test
  func allowsTextExactlyAtTheStrictestLimit() {
    let atLimit = SocialPostDraft(text: String(repeating: "a", count: 300))
    let overLimit = SocialPostDraft(text: String(repeating: "a", count: 301))
    let destinations = [destination(.mastodon, text: 500), destination(.bluesky, text: 300)]

    #expect(policy.issues(for: atLimit, destinations: destinations).isEmpty)
    #expect(policy.issues(for: overLimit, destinations: destinations).contains(.textTooLong(maximum: 300)))
  }

  @Test
  func allowsImageCountExactlyAtTheStrictestLimit() {
    let images = (0..<4).map { _ in SocialDraftImage(data: Data(repeating: 0, count: 1), mimeType: "image/png") }
    let draft = SocialPostDraft(text: "Pics", images: images)
    let destinations = [destination(.mastodon, images: 8), destination(.bluesky, images: 4)]

    #expect(policy.issues(for: draft, destinations: destinations).isEmpty)
  }

  /// Replies and quotes are source-locked: they only exist on the network of
  /// the post being answered.
  @Test
  func allowsAReplyThatStaysOnItsOwnNetwork() {
    let draft = SocialPostDraft(
      text: "Replying",
      replyTo: SocialPostID(network: .bluesky, rawValue: "at://reply")
    )

    #expect(policy.issues(for: draft, destinations: [destination(.bluesky)]).isEmpty)
  }

  @Test
  func rejectsAReplyFannedOutToTheOtherNetwork() {
    let draft = SocialPostDraft(
      text: "Replying",
      replyTo: SocialPostID(network: .bluesky, rawValue: "at://reply")
    )

    #expect(
      policy.issues(for: draft, destinations: [destination(.mastodon)]).contains(.unsupportedReplyDestination)
    )
    // Including both networks is still wrong: Mastodon has no such parent.
    #expect(
      policy.issues(for: draft, destinations: [destination(.mastodon), destination(.bluesky)])
        .contains(.unsupportedReplyDestination)
    )
  }

  @Test
  func rejectsAQuoteFannedOutToTheOtherNetwork() {
    let draft = SocialPostDraft(
      text: "Quoting",
      quoteOf: SocialPostID(network: .mastodon, rawValue: "109")
    )

    #expect(policy.issues(for: draft, destinations: [destination(.mastodon)]).isEmpty)
    #expect(
      policy.issues(for: draft, destinations: [destination(.bluesky)]).contains(.unsupportedQuoteDestination)
    )
  }

  /// Content warnings and visibility are Mastodon-shaped; they are allowed,
  /// but only when the post is going to exactly one place.
  @Test
  func allowsNetworkSpecificFieldsOnASingleDestination() {
    let warned = SocialPostDraft(text: "Spoilers", contentWarning: "Ending")
    let unlisted = SocialPostDraft(text: "Quiet", visibility: "unlisted")

    #expect(policy.issues(for: warned, destinations: [destination(.mastodon)]).isEmpty)
    #expect(policy.issues(for: unlisted, destinations: [destination(.mastodon)]).isEmpty)
  }

  @Test
  func rejectsNetworkSpecificFieldsAcrossMultipleDestinations() {
    let issues = policy.issues(
      for: SocialPostDraft(text: "Quiet", visibility: "unlisted"),
      destinations: [destination(.mastodon), destination(.bluesky)]
    )

    #expect(issues.contains(.networkSpecificFieldsRequireSingleDestination))
  }

  /// A destination that never declared a byte ceiling must not be treated as
  /// having one of zero.
  @Test
  func ignoresDestinationsWithoutAByteLimit() {
    let draft = SocialPostDraft(
      text: "Photo",
      images: [SocialDraftImage(data: Data(repeating: 0, count: 5_000), mimeType: "image/jpeg")]
    )

    let issues = policy.issues(
      for: draft,
      destinations: [destination(.mastodon), destination(.bluesky)]
    )

    #expect(!issues.contains(.imageTooLarge(maximumBytes: 0)))
    #expect(issues.isEmpty)
  }

  @Test
  func reportsEveryViolationAtOnce() {
    let draft = SocialPostDraft(
      text: String(repeating: "a", count: 400),
      images: (0..<6).map { _ in SocialDraftImage(data: Data(repeating: 0, count: 50), mimeType: "image/png") },
      contentWarning: "Spoiler"
    )

    let issues = policy.issues(
      for: draft,
      destinations: [destination(.mastodon, text: 500, images: 8), destination(.bluesky, text: 300, images: 4)]
    )

    // The composer shows all blockers at once rather than one per attempt.
    #expect(issues.contains(.textTooLong(maximum: 300)))
    #expect(issues.contains(.tooManyImages(maximum: 4)))
    #expect(issues.contains(.networkSpecificFieldsRequireSingleDestination))
  }
}

private func destination(
  _ network: SocialNetwork,
  text: Int = 500,
  images: Int = 4,
  maximumImageBytes: Int? = nil
) -> SocialPostDestination {
  SocialPostDestination(
    accountID: SocialAccountID(network: network, rawValue: "account"),
    configuration: SocialClientConfiguration(
      capabilities: .dailyClient,
      limits: SocialLimits(
        maximumTextLength: text,
        maximumImageCount: images,
        maximumImageBytes: maximumImageBytes
      )
    )
  )
}
