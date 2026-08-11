# Unified Social Profile Design Spec

Source: New destination from unified timeline and search people results
Decision: Standard pushed profile with a shared cross-network hierarchy; unattended, per recommendation

## Intent

Job of this surface: Let someone identify a Mastodon or Bluesky author, understand their relationship to that account, and browse their recent posts without leaving IceCubes.

Primary action/content: Read the profile and its author feed; Follow is the primary action when the profile is not the signed-in identity.

Emotional context: A quick context check during routine timeline browsing, where an inert author row or a modal dead end breaks trust.

## Concept

Use a normal navigation push with a profile header followed by the author feed. This matches the profile model people know from Mastodon, Bluesky, and Apple contact-style detail screens, preserves Back navigation, and naturally supports opening another author from a repost. An external-browser profile was rejected because it abandons the active account and app context. A sheet preview was rejected because profiles are a durable navigation destination with deeper content, not a short scoped task.

Reference patterns: Mastodon and Bluesky native profile hierarchy, Apple Contacts detail navigation, and IceCubes' existing account detail screen.

## Navigation Model

- Tapping an avatar, display name, or handle in a unified post pushes the profile in the existing NavigationStack.
- Tapping a person in unified search pushes the same destination.
- Back returns to the exact timeline or search position.
- Selecting an author in the profile feed can push another profile using the same destination.

## Hierarchy

1. Identity: banner/avatar, display name, handle, network, and biography.
2. Relationship actions and follower/following/post counts.
3. Recent posts from the selected profile.

## Layout

- iPhone: Single scrolling list; identity header uses full available width, with controls wrapping vertically at large Dynamic Type sizes.
- iPad: The same pushed destination uses the existing regular-width navigation column and flexible margins.
- Mac Catalyst: The destination remains in the current navigation stack, supports pointer/keyboard activation, and avoids controls at the window bottom.

## Components

- Standard NavigationLink push and system Back control, following Apple HIG familiarity and agency guidance.
- List-backed author feed with stable SocialPost IDs and one concrete row view per item (Apple HIG: lists-and-tables; SwiftUI ForEach guidance).
- System text styles, semantic foreground colors, and leading/trailing alignment (Apple HIG: typography, color, right-to-left).
- Avatar is 88x88pt; interactive author regions and buttons provide at least the iOS 44x44pt default target and macOS 28x28pt default target (Apple HIG: accessibility).
- Follow uses a bordered-prominent Button. Secondary mute/block actions use a Menu so color is not the only signal (Apple HIG: buttons, accessibility).
- No custom Liquid Glass in content. Navigation chrome inherits the system material automatically (Apple HIG: materials).

## States

- Empty: Keep the identity header visible and explain that the profile has no posts.
- Loading: Keep the preview identity visible and show a labeled ProgressView for profile/feed hydration.
- Error: Keep available identity/posts visible and provide an inline Retry action.
- Active/in-progress: Disable relationship controls while an update is running; preserve content and show pagination progress at the feed end.

## Motion & Interaction

- Use the standard navigation push and Back transition; do not add custom motion.
- A relationship update changes only after the service accepts it, then refreshes server relationship metadata.
- Author links have combined accessibility labels containing display name, handle, and network.

## Follow-ups / Out of Scope

- Followers/following lists.
- Profile media-only feeds, lists, starter packs, pinned posts, and reporting UI.
