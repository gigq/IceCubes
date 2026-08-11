# Account Center Design Spec

Source: Redesign of the existing single-account avatar menu
Decision: Grouped Account Center approved during dual-network planning

## Intent

Job of this surface: Let a person see, add, switch, and remove their Mastodon and Bluesky identities without changing the app's navigation model.

Primary action/content: Select the active identity for each network.

Emotional context: A quick, low-risk context switch that must make the posting and interaction identity unambiguous.

## Concept

The existing toolbar avatar becomes a compact stack containing the active Mastodon and Bluesky avatars. Activating it presents one system sheet, grouped by network, with exactly one selected identity in each populated group. Adding an identity starts with a network choice. A sidebar account source and a persistent top-level network picker were rejected because account administration is secondary to reading the timeline.

Reference patterns: Apple Mail's account grouping, IceCubes' existing account switcher, and the native Bluesky account flow.

## Navigation Model

- Enter from the existing account toolbar position on every primary tab.
- Present as a sheet on iPhone and visionOS, and as a platform-standard sheet/popover where the existing adaptive presentation chooses it on iPad and Mac.
- Push network-specific sign-in inside the presentation; dismiss back to the originating tab after success.

## Hierarchy

1. Active Mastodon and Bluesky identities.
2. Other saved identities grouped by network.
3. Add account, account settings, and sign-out/remove actions.

## Layout

- iPhone: Inset grouped list in a medium/large sheet; avatar, display name, handle, network label, and checkmark are one row.
- iPad: Centered sheet or popover with the same list and readable maximum width.
- Mac: Resizable sheet with keyboard selection and standard contextual account actions.
- visionOS: Sheet with at least 60x60pt interactive row targets and no content-layer glass.

## Components

- Standard toolbar `Button`, `sheet`, `List`, `Section`, `NavigationStack`, and `Label` components.
- Interactive targets are at least 44x44pt on iOS/iPadOS, 28x28pt on macOS, and 60x60pt by default on visionOS.
- Network identity never relies on color alone: every account row includes a localized Mastodon or Bluesky text label and accessibility value.

## States

- Empty: Explain that an account is required and offer Mastodon and Bluesky sign-in actions.
- Loading: Keep the selected row visible and show progress next to the account being restored.
- Error: Place a specific retry or sign-in action beside the affected network.
- Active: Show one checkmark per populated network and expose destructive removal separately.

## Motion & Interaction

- Use system sheet and row-selection transitions; respect Reduce Motion.
- The stacked toolbar avatars update in place after selection without decorative animation.

## Follow-ups / Out of Scope

- More than one simultaneously active identity per network.
- Bluesky custom-labeler management.

