# Dual-Destination Composer Design Spec

Source: Extension of the existing IceCubes composer
Decision: Shared-subset destination chips; replies and native quotes source-locked

## Intent

Job of this surface: Compose once and publish intentionally to Mastodon, Bluesky, or both without hiding network-specific constraints.

Primary action/content: Edit and send the post draft.

Emotional context: Focused creation with high sensitivity to accidental destinations and duplicate posts.

## Concept

The existing editor gains destination chips beneath its navigation header. New posts can select either or both active identities. When both are selected, the editor exposes only shared fields and validates against the stricter limit. Replies and native quotes show a locked source chip. Separate full editors per network were rejected because they double editing effort and make divergence easy to miss.

Reference patterns: Mail recipient tokens, IceCubes' existing editor, and the native Bluesky composer.

## Navigation Model

- Preserve the current modal composer and dismissal behavior.
- Destination chips open a compact account selector for new posts only.
- A partial failure stays in the composer/result presentation and offers Retry Failed.

## Hierarchy

1. Editable text and attached media.
2. Selected destination identities and validation state.
3. Shared metadata such as alt text and language.
4. Network-specific controls when exactly one compatible destination is selected.

## Layout

- iPhone: Wrapping destination chips above the editor with the send action in the existing toolbar.
- iPad/Mac: Preserve current editor width; use keyboard-focusable destination controls.
- visionOS: Keep chips and send action in the interactive control layer with 60x60pt default targets.

## Components

- Standard `Button`, `Menu`, `TextEditor`, attachment controls, toolbar actions, alerts, and progress indicators.
- Use localizable full-sentence validation messages adjacent to the affected control.
- Use system text styles and flexible layouts for Dynamic Type and localization.

## States

- Empty: Send remains disabled until at least one destination and publishable content exist.
- Loading: Show destination-specific progress without clearing the draft.
- Error: Preserve successful remote IDs, identify failed destinations, and retry only failures.
- Active: Show remaining capacity based on the strictest selected destination.

## Motion & Interaction

- Destination changes update constraints immediately with standard control feedback.
- Never auto-delete a successfully published post to simulate cross-network atomicity.

## Follow-ups / Out of Scope

- Per-network divergent copies in one composer.
- Automatic cross-network link copies for replies or quotes.
