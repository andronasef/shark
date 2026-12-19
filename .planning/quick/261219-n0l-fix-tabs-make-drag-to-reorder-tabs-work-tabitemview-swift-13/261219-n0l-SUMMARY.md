---
phase: quick-261219-n0l
plan: 01
subsystem: tabs
tags: [tabs, drag-drop, shortcuts]
status: complete
commits: 1
plan_head_before: 8876c8bd16a935b73fecdd8a5d133e26040ec739
plan_head_after: d1acde8fa6a5d035676254b249a1994c41df735b
key-files:
  modified:
    - Sources/Shark/State/WorkspaceState.swift
    - Sources/Shark/Services/ShortcutStore.swift
    - Sources/Shark/SharkApp.swift
    - Sources/Shark/Views/Workspace/TabItemView.swift
    - Sources/Shark/Views/Workspace/TabStripView.swift
    - Sources/Shark/Views/Help/HelpView.swift
    - Tests/SharkTests/WorkspaceStateTests.swift
    - website/src/data/features.ts
    - CHANGELOG.md
    - DESIGN.md
    - Sources/Shark/Resources/*.lproj/Localizable.strings (8)
actuals:
  tasks: 3
  commits: 1
---

# Quick 261219-n0l: Tab drag-to-reorder fix and Move Tab Left/Right

One commit, `d1acde8` (`fix(tabs): make drag-to-reorder work and add Move Tab Left/Right`).

## What changed

- `WorkspaceState.moveTab(id:to:)` now takes an insertion slot, like `Array.move(fromOffsets:toOffset:)`. It subtracts one when moving right, which removes the old off-by-one. `moveTab(id:by:)` and `canMoveTab(id:by:)` share one clamping helper, so the menu's disabled state matches what the move does.
- `TabItemView` has a single `TabDropDelegate` on each tab. It does the live reorder in `dropEntered`, and for file drags it only spring-loads the tab and refuses the drop. Text dragged in from another app is refused when no in-app tab drag is running. The old separate URL `dropDestination` that swallowed tab drags and the insertion-bar overlays and state are gone from `TabItemView` and `TabStripView`.
- `onDrag` polls `NSEvent.pressedMouseButtons` at 10 Hz and clears `draggedTabID` once the button is released. This covers drops outside the strip and Esc cancels. A `ponytail:` comment records the ceiling.
- New commands Tab › Move Tab Left and Move Tab Right, defaulting to ⌥⇧⌘← and ⌥⇧⌘→. They are rebindable and disabled at the group edges.
- Help, the website features catalog, DESIGN.md, CHANGELOG (User Changelog, Added, Fixed) and all 8 `Localizable.strings` are updated.

## Verification

- `swift test --filter 'WorkspaceStateTests|ShortcutStoreTests'`: green. The five new tests are the move right/left by slot, move to end, by-offset and bounds, and snapshot order round-trip. The existing `testMoveTabClampsToGroup` still passes.
- `swift build`: green. The plan's grep acceptance checks pass: no insertion-state identifiers remain, no `dropDestination`, one `validateDrop`, `pressedMouseButtons` present, `.fileURL` appears twice.
- Full `swift test`: 577 XCTest tests with 5 skipped and 0 failures, plus 80 Swift Testing tests passed.
- Localization checks: "Move Tab Left", "Move Tab Right" and the new Help string are in 8 of 8 catalogs.

## Live app check: only partly done

- `bash scripts/run.sh` built, signed and relaunched `Shark.app`. cua-driver confirmed the Tab menu lists "Move Tab Left" and "Move Tab Right".
- **The drag steps were not done.** The dev Shark window is on another macOS Space (not on screen), so synthetic mouse drags would not drive a real drag session. I did not try. That leaves these unverified in the running app:
  - drag reorder in both directions
  - the foreign-text refusal after a cancelled drag
  - file spring-loading, including whether the `.forbidden` proposal from `dropUpdated` still lets it fire
  - the menu items' disabled states
  - shortcut presses
  - relaunch order restore
- If spring-loading stops firing, the plan's fallback is to return nil from `dropUpdated` for file drags.
- `scripts/run.sh` ran `pkill -x Shark`, which closed the installed `/Applications/Shark.app` that was running. The repo's `Shark.app` is now the running instance.

## Not done

- The website build was not run, because `website/node_modules` is absent and installing would be a metered download.

## Deviations from plan

None. The "old two-word tab Drag key" in the plan was actually the `Reorder tabs.` string; the shared `Drag` key is used elsewhere, so it stays. `Reorder tabs.` was replaced in all 8 catalogs.

## Known stubs

None.
