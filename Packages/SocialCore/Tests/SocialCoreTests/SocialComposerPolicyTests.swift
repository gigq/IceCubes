import Foundation
import Testing
@testable import SocialCore

struct SocialComposerPolicyTests {
  private let policy = SocialComposerPolicy()

  @Test
  func usesStrictestDestinationLimits() {
    let draft = SocialPostDraft(
      text: String(repeating: "a", count: 301),
      images: (0..<5).map { _ in SocialDraftImage(data: Data(), mimeType: "image/jpeg") }
    )

    let issues = policy.issues(
      for: draft,
      destinations: [destination(.mastodon, text: 500, images: 8), destination(.bluesky, text: 300, images: 4)]
    )

    #expect(issues.contains(.textTooLong(maximum: 300)))
    #expect(issues.contains(.tooManyImages(maximum: 4)))
  }

  @Test
  func locksRepliesAndQuotesToTheirSourceNetwork() {
    let draft = SocialPostDraft(
      text: "Reply",
      replyTo: SocialPostID(network: .bluesky, rawValue: "at://reply"),
      quoteOf: SocialPostID(network: .bluesky, rawValue: "at://quote")
    )

    let issues = policy.issues(
      for: draft,
      destinations: [destination(.mastodon), destination(.bluesky)]
    )

    #expect(issues.contains(.unsupportedReplyDestination))
    #expect(issues.contains(.unsupportedQuoteDestination))
  }

  @Test
  func requiresSingleDestinationForNetworkSpecificFields() {
    let draft = SocialPostDraft(text: "Hello", contentWarning: "Spoiler")

    let issues = policy.issues(
      for: draft,
      destinations: [destination(.mastodon), destination(.bluesky)]
    )

    #expect(issues.contains(.networkSpecificFieldsRequireSingleDestination))
  }

  @Test
  func usesStrictestImageByteLimit() {
    let draft = SocialPostDraft(
      text: "Hello",
      images: [SocialDraftImage(data: Data(repeating: 0, count: 11), mimeType: "image/png")]
    )

    let issues = policy.issues(
      for: draft,
      destinations: [destination(.mastodon), destination(.bluesky, maximumImageBytes: 10)]
    )

    #expect(issues.contains(.imageTooLarge(maximumBytes: 10)))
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
