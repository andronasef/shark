---
phase: quick-261219-n0o
plan: 01
subsystem: sidebar
tags: [sidebar, hover, safe-area, macos-27, github-6]
status: complete
commits: 1
plan_head_before: 299f389
plan_head_after: 32faeac
requirements: [quick-261219-n0o]
key-files:
  modified:
    - Sources/Shark/Views/Sidebar/PlacesSidebarView.swift
    - Sources/Shark/Views/Sidebar/SidebarHover.swift
    - DESIGN.md
    - CHANGELOG.md
  deleted:
    - Tests/SharkTests/SidebarHoverTrackerTests.swift
actuals:
  tasks: 2
  commits: 1
---

# Phase quick-261219-n0o Plan 01: Sidebar click/hover one row low on macOS 27 (GitHub #6)

The sidebar scroll view now ignores the top container safe area and pads its rows by `9 + topInset` (inset read with `onGeometryChange`, no zero guard); the pointer tracker is gone and `sidebarHover(perform:)` forwards to plain `onHover`.

Commit: `32faeac fix(sidebar): click and hover the row under the pointer on macOS 27 (#6)` (the five declared paths, tracker test deleted with `git rm`).

## What changed
- `PlacesSidebarView.swift`: `topInset` state (starts at 52), `.padding(.top, 9 + topInset)`, `.ignoresSafeArea(.container, edges: .top)` plus `.onGeometryChange` after `.scrollIndicators(.hidden)`; tracker state and install line removed. Line numbers had shifted from the plan; the 299f389 edit did not touch this region.
- `SidebarHover.swift`: tracker class, modifier and install function removed; one `sidebarHover(perform:)` forwarder. All seven call sites (including `ServersSidebarSection.swift`) untouched.
- `DESIGN.md` hover bullet rewritten; `CHANGELOG.md` Fixed entry plus one User Changelog highlight (now 5 total, the maximum).

## Verification
- `swift build` passes. `swift test`: 80 tests in 21 suites passed.
- macOS 26.6.2 (this Mac), window 1680 x 915, Places sidebar, frames from the accessibility tree (screen coordinates), same window size before and after:

| State | Result |
| --- | --- |
| Windowed | All 17 rows and headings identical to baseline (x, y, w, h), e.g. Recents y=91, Shared y=123, Favorites y=169, Locations y=485, Tags y=671. Measured top inset: 52 pt (window-relative Recents y = 61 = 9 + 52). |
| Full screen (View > Enter Full Screen) | y of every row equals the baseline (Recents 61, Shared 93, Favorites 139, ... window-relative). |

- Note on x/w: after the first full-screen toggle, a few rows (Recents, Macintosh HD, Network) reported x=14/w=240 vs x=24/w=220 and "Contains current folder" labels dropped from Work/Content. The screenshot shows why: the running app had navigated to Macintosh HD and the keyboard focus ring sat on Network, so those frames are focus/selection-state wrappers, not layout. Every y was unchanged. I could not tell what moved the app's selection (probably the menu-driven full-screen toggling); it is state drift in the running app, not from the change.

## NOT verified live (be explicit)
- **Hover**: needs the real pointer (cua-driver desktop/foreground scope), which I did not move without authorization. Not verified.
- **Clicks**: cua-driver pixel clicks were refused (`screenshot_context_missing` / `capture_not_found`), so clicking Desktop/Applications by pointer was not tested.
- **Toolbar hidden**: Shark's View menu has no Hide Toolbar item, so that state was not measured. **Scrolled-sidebar** rows passing the top edge: no baseline taken, not compared.
- The macOS 26 visual/hover/click equivalence is therefore only supported by the identical row frames (windowed and full screen) and the green test suite. macOS 27 behaviour rests on the reporter's 27.2.1 sweep in GitHub #6.

## Deviations from Plan
- Measurements limited as above (no Hide Toolbar item in the app; click/hover tooling unavailable). No frame differed by more than 0.5 pt in y.
- `.planning/state.json` was already modified before this run and was left alone.

## Known Stubs
None.

## Self-Check: PASSED
- 32faeac is HEAD; `git show --name-status` lists exactly the 5 paths; no tracker identifiers remain in Sources or Tests.
