# Unified Timeline Design Spec

Source: Extension of the existing IceCubes home timeline
Decision: Globally chronological unified feed with optional network filters

## Intent

Job of this surface: Let a person read both active social feeds as one calm, continuous timeline while always understanding each post's source.

Primary action/content: Read and interact with posts in source order.

Emotional context: Frequent, low-friction browsing where unstable rows or surprising account actions destroy trust.

## Concept

The existing timeline remains the visual anchor. Mastodon and Bluesky pages are merged deterministically by timestamp and every row gains a small network/account source badge. The navigation title menu selects Unified, Mastodon, or Bluesky without adding another top-level tab. Separate source columns and network sections were rejected because they fragment reading and no longer provide a single chronological view.

Reference patterns: Apple Mail's unified inbox source identity, IceCubes' native timeline density, and Bluesky's post/thread affordances.

## Navigation Model

- Home continues to occupy the current tab/sidebar destination.
- A title menu changes the feed filter without changing navigation state.
- Tapping a row opens the source-native thread through the shared router.

## Hierarchy

1. Post author, content, and media.
2. Interaction controls and source account context.
3. Compact Mastodon or Bluesky source badge.

## Layout

- iPhone: Existing single-column timeline and toolbar.
- iPad/Mac: Existing split/sidebar-adaptive timeline width and detail navigation.
- visionOS: Existing window composition with source controls kept in the navigation layer.

## Components

- Preserve the existing `List`/lazy timeline row shape and system refresh/navigation controls.
- Rows have stable canonical IDs and one concrete top-level container.
- The badge uses a symbol plus localized text/accessibility value; color is supplementary.
- Do not apply Liquid Glass to rows or static badges. System navigation controls provide the appropriate material automatically.

## States

- Empty: Distinguish no accounts, both feeds empty, and a selected filter with no content.
- Loading: Restore each source's cache immediately and refresh independently.
- Error: Keep healthy-source content visible and show a retry for only the failed source.
- Active: Keep every source in newest-first timestamp order during pagination and filter changes.

## Motion & Interaction

- Preserve existing scrolling and refresh behavior.
- Insert refreshed rows using existing timeline animations, reduced or removed under Reduce Motion.

## Follow-ups / Out of Scope

- A globally ranked cross-network algorithm.
- Deduplication of bridged or manually cross-posted content.
