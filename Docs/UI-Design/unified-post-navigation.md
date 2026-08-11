# Unified Post Navigation Design Spec

Source: Correction to navigation in shared Mastodon and Bluesky post rows
Decision: Explicit profile and conversation hit regions

## Intent

Job of this surface: Let someone predictably open either an author's profile or a post's full conversation from every unified feed.

Primary action/content: Reading the post and opening its conversation. Author identity remains a distinct secondary destination.

Emotional context: Fast timeline scanning where an unexpected destination makes the interface feel unreliable.

## Concept

Split each post header into two controls. The avatar, display name, handle, and network badge open the profile. The timestamp and trailing disclosure chevron open the conversation. The visible post content also opens the conversation, while reply, repost, like, quote, and bookmark keep their existing independent actions.

A single row-wide profile link was rejected because SwiftUI promotes it to list-row navigation and makes the body route to the wrong destination. Removing the chevron was rejected because it would make the conversation destination less discoverable. A context menu was rejected because opening a post or profile is primary navigation, not a hidden secondary action.

## Navigation Model

- Profile and conversation use standard pushes in the existing `NavigationStack`.
- Back returns to the exact feed, search result, profile feed, or conversation position.
- A conversation shows the selected post and the surrounding source-native thread, including replies.
- Author controls inside a conversation push the same unified profile destination.

## Hierarchy

1. Author identity control.
2. Timestamp and disclosure control.
3. Post content and media conversation control.
4. Independent engagement controls.

## Layout

- iPhone/iPad: Each header control provides at least a 44x44pt activation region. Identity receives flexible width; timestamp and chevron stay trailing.
- Mac Catalyst: Controls remain pointer- and keyboard-activatable, with at least the platform-standard 28pt control height.
- Large Dynamic Type: Identity text truncates before displacing the trailing conversation control; the post body grows vertically.
- Right-to-left layouts: Leading/trailing placement follows the environment, and the system `chevron.right` symbol mirrors automatically.

## Components

- Use plain SwiftUI `Button` controls for explicit activation and standard navigation destinations for pushes (Apple HIG: buttons, disclosure-controls, gestures).
- Keep the timeline and conversation as `List` content with stable post IDs and a unary shared row (Apple HIG: lists-and-tables; SwiftUI ForEach guidance).
- Use semantic colors, Dynamic Type styles, localized accessibility labels, and SF Symbols (Apple HIG: accessibility, color, sf-symbols, typography).
- Keep content surfaces free of custom Liquid Glass; navigation chrome inherits system materials.

## States

- Loading: Show the selected post immediately while its conversation loads, with a labeled progress row.
- Error: Keep the selected post visible and offer an inline Retry action.
- Empty replies: Explain that the post has no replies yet without hiding the post.
- Active: Display surrounding posts in service-provided thread order and omit hidden moderation results.

## Motion & Interaction

- Use standard push and Back transitions and respect Reduce Motion.
- Profile and conversation controls have distinct accessibility labels and hints.
- Engagement controls never trigger navigation.

## Follow-ups / Out of Scope

- Visual tree connectors for deeply nested replies.
- Cross-network conversation stitching.
