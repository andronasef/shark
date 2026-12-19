---
phase: quick-261219-n0m
plan: 01
subsystem: folder-size
tags: [swiftui, appkit, folder-size, status-bar]
status: complete
requirements: [quick-261219-n0m]
key-files:
  created:
    - Sources/Shark/Views/Operations/FolderSizeWindow.swift
  modified:
    - Sources/Shark/Services/FolderSizeCalculator.swift
    - Sources/Shark/State/NavigationState.swift
    - Sources/Shark/Views/Directory/DirectoryView.swift
    - Sources/Shark/Services/CommandPaletteService.swift
    - Sources/Shark/Views/Inspector/GetInfoExtras.swift
    - Tests/SharkTests/FolderSizeTests.swift
    - Tests/SharkTests/ExplorerServicesTests.swift
    - CHANGELOG.md
    - DESIGN.md
    - website/src/data/features.ts
metrics:
  completed: 2026-12-19
  tasks: 3
  commits: 1
  plan_head_before: d1acde8fa6a5d035676254b249a1994c41df735b
  plan_head_after: ee731e1
---

# Phase quick-261219-n0m Plan 01: Calculate Size feedback Summary

Calculate Size now opens a native window with a live total and item count, Cancel, then the final size and Done. The calculator gained lock-protected progress and cancel, and the status bar no longer shows Zero KB for an uncalculated folder.

## What changed
- `FolderSizeCalculator`: `FolderSize` (bytes, items), lock-protected `FolderSizeProgress`, `progress(for:)`, `cancel(_:)`. The scan seam is now `(URL, FolderSizeProgress)`. Packages are descended, so apps count.
- `FolderSizeWindowController.show(urls:)`: 320 pt window, polled every 0.25 s. Closing, Esc or Cancel stops the calculation, unless another open size window shows the same folder. Called from the folder context menu and the command palette (title "Folders in <folder>").
- `selectedTotalSize` is now `Int64?` (nil = a selected folder has no size yet). New `isCalculatingSelection`. The status bar shows "N selected (Calculating…)", or just "N selected" when unknown. Get Info's multi-item line drops the size when unknown.
- Added "Calculating…" and "Folders in %@" to all 8 Localizable.strings. Updated CHANGELOG (Fixed bullet plus one User Changelog highlight, 3 total), DESIGN.md and features.ts.

## Verification
- `swift build` OK. Full `swift test`: all suites passed (83 Swift Testing tests, XCTest 0 failures; LocalizationTests included).
- New tests: package contents count (15 bytes, 7 items), live progress, cancel caches nothing and keeps a finished result, selection total nil/calculating.
- Commit: `ee731e1 fix(size): show Calculate Size progress in a window with Cancel` (19 files, staged by name). Nothing pushed or tagged.

## Deviations from Plan
- TDD red phase was not run separately: tests and implementation were written in one pass, then run green.
- Branch note: HEAD is `main` (protected by the pre-commit assertion), and I committed there because the dispatch said sequential on the primary checkout and earlier batch items (8876c8b, d1acde8) landed on main the same way.

## Not done
- Running-app check (`scripts/run.sh`, window, Cancel, Done, status bar, light/dark) was NOT performed. The window and status-bar behavior is verified only by build and unit tests, not visually.
- Website build skipped: `website/node_modules` is not installed (not installed on purpose).
- No `.planning/WINDOWS.md` entries were added (no stubs).

## Known Stubs
None.

## Self-Check: PASSED
FolderSizeWindow.swift exists; commit ee731e1 is on HEAD; both new keys occur once in each of the 8 strings files.
