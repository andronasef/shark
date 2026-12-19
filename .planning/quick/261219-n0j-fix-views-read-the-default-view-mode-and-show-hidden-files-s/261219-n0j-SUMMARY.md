---
phase: quick-261219-n0j
plan: 01
status: complete
commits: 1
plan_head_before: 304f3a9
plan_head_after: 8876c8b
actuals:
  tasks: 2
  commits: 1
---

# Quick 261219-n0j: New panes read Default View Mode and show-hidden settings

Every new pane (new tab, split pane, Connect to Server, tab-group restore) now opens in Settings › Browsing › Default View Mode with the hidden-files default, instead of always Icons / hidden off.

## Changes (commit 8876c8b, `fix(views): ...`)
- `SharkSettings.swift`: `DefaultViewModeSetting.preferredViewMode(in:)` (nonisolated; unset/garbage -> Details).
- `NavigationState.swift`: both inits take `defaults:` and set `viewMode` / `showHiddenFiles` before full init (no didSet); `showHiddenFiles.didSet` reloads only if `loadedURL != nil || isLoading`, so restore/duplicate start no read (restored server tabs do not connect at launch).
- `WorkspaceSnapshot.swift`: `decodedViewMode` fallback is the setting, not Icons.
- Tests: new `DefaultViewSettingsTests` (injected, removed UserDefaults suite); `testArrowKeyNavigation` now sets `.grid` explicitly.
- `features.ts` (new `default-view` entry, hidden-files sentence; views group now 12), `CHANGELOG.md` (User Changelog line + Fixed entry).

## Verification
- `swift test`: 572 tests, 5 skipped, 0 failures; Swift Testing run 80 tests passed (includes the 4 new).
- Grep gates / features.ts load check (12 views features) met.
- Website `npm run build` skipped: `website/node_modules` absent, not installed (metered connection).
- Running-app check NOT done: I did not run `scripts/run.sh` or drive the UI, so new-tab behaviour in the live app is unverified (see plan human-check).

## Deviations
None. No stubs. Only the declared files were committed.

## Self-Check: PASSED
