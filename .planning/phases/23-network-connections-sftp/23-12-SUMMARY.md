---
phase: 23-network-connections-sftp
plan: 12
subsystem: sftp-quick-look
tags: [sftp, quick-look, preview, cancel, size-limit]

requires:
  - phase: 23-11
    provides: RemoteEditCache session root and clear(), SFTPTransfers.post(notice:seconds:), fulfilPromise with a custom title
provides:
  - "RemoteEditCache.previewFolder(): a 0700 per-run folder under the session root, removed by clear() on quit"
  - "QuickLookCoordinator.prepareRemote(_:), the remote branch of toggleQuickLook, isPreparing, cancelPreparing()"
  - "RemotePreviewDecision (download / tooLarge / ignore) with the 50_000_000 byte limit"
affects: [23-13, 23-15]

actuals:
  tokens: 9000
  tasks: 2
  commits: 2

tech-stack:
  added: []
  patterns:
    - "A preview is a normal download job (Preparing preview row, per-server limit, Cancel) into a throwaway folder, then the unchanged panel code runs on the local copy"
    - "The remote branch lives under #if Sparkle; local-only input never enters it"

key-files:
  created: []
  modified:
    - Sources/Shark/Services/QuickLookCoordinator.swift
    - Sources/Shark/Services/SFTP/RemoteEditCache.swift
    - Tests/SharkTests/RemoteEditTests.swift
    - Sources/Shark/Resources/*.lproj/Localizable.strings (all 8)

key-decisions:
  - "The remote toggle fetches the panel lazily, when the copy is ready, so a cancelled preview never touches QLPreviewPanel."
  - "Space again on the same selection closes the panel (remoteKey holds the server URLs behind the local copies); Space during a download cancels it, for local or remote input."
  - "A failed listing or download shows no extra message beyond the row the download job already leaves; the preview just does not open."

requirements-completed: []

coverage:
  - id: Q1
    description: "Space on a server file under 50 MB downloads it behind a Preparing preview row and hands the cached copy to Quick Look; the copy sits in the 0700 session folder"
    requirement: SFTP-02
    verification:
      - kind: integration
        ref: "Tests/SharkTests/RemoteEditTests.swift#testPrepareRemoteDownloadsPreviewCopy"
        status: pass
    human_judgment: false
  - id: Q2
    description: "A file over 50 MB downloads nothing and the status bar says Too large to preview (over 50 MB). Open it to view.; folders are skipped; the size rule at 50_000_000 and 50_000_001"
    requirement: SFTP-02
    verification:
      - kind: unit
        ref: "Tests/SharkTests/RemoteEditTests.swift#testRemotePreviewDecision"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/RemoteEditTests.swift#testPrepareRemoteRefusesBigFileAndSaysSo"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/RemoteEditTests.swift#testPrepareRemoteSkipsFolders"
        status: pass
    human_judgment: false
  - id: Q3
    description: "Space again and Esc stop a queued preview download, remove its row and open no panel"
    requirement: SFTP-02
    verification:
      - kind: integration
        ref: "Tests/SharkTests/RemoteEditTests.swift#testSpaceAgainCancelsAPreviewDownload"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/RemoteEditTests.swift#testEscCancelsAPreviewDownload"
        status: pass
    human_judgment: false
  - id: Q4
    description: "In the running app: Space on a server file shows the real Quick Look panel on the copy, the row's Cancel button works, and the notice reads right in the status bar"
    requirement: SFTP-02
    verification: []
    human_judgment: true
    rationale: "The panel and status bar are real AppKit UI and need a live server (Remote Login stays off here). The preparation, limit and cancel logic is tested against the throwaway sshd; the live pass is owed to the 23-13 manual check."

duration: 14min
completed: 2026-12-04
status: complete
commits: 2
plan_head_before: 225b9c2c8b4568c05565ef071517361c3415ce6f
plan_head_after: 27559a8c70db60ae661212c87fec0811ad98a64a
---

# Phase 23 Plan 12: Quick Look for server files Summary

Space on a server file downloads it to a private 0700 preview folder behind a Preparing preview row and opens the normal Quick Look panel on the copy, with a 50 MB cap and cancel by Space, Esc or the row.

## Performance

- **Duration:** about 14 min
- **Tasks:** 2 of 2 (Task 1 tracer, Task 2 tdd)
- **Files:** 11 changed (220 insertions), 0 new
- **Tests:** `swift test` runs 539 XCTest tests (4 skipped, 0 failures) and 75 swift-testing tests, up from 533 XCTest after 23-11. `swift build` and `swift build --disable-default-traits` are green.

## Accomplishments

- Tracer: `testPrepareRemoteDownloadsPreviewCopy` fetches a file from the throwaway sshd through the real download job, sees the Preparing preview row, and checks the copy's bytes and that it sits in the preview folder. The tracer gate (automated-only verify) passed before Task 2.
- `toggleQuickLook` has one remote guard, so ContentView Space, all context menus and Miller's preview button are covered with no caller change. Local-only input takes the old path unchanged.
- `RemotePreviewDecision.decide` is pure: nil and folders are ignored, 50_000_000 bytes downloads, one more is too large. `prepareRemote` reads one fresh listing per parent folder, keeps only downloadable entries, and when the limit alone leaves nothing posts the 5 s status bar notice instead of an alert.
- Cancel: Space again cancels the download task (the download job removes its row and partial file); a local key monitor cancels on Esc and swallows that key, and is removed in every exit path. Tests drive both against a download held in the queue by filling the server's two transfer slots, so they do not race.

## Task Commits

1. **Task 1 (tracer): quick look for server files** - `72b92d8` (feat)
2. **Task 2: limit and cancel remote previews** - `27559a8` (feat)

## Decisions Made

See `key-decisions` above.

## Deviations from Plan

### Adjustments to the plan's wording

- Task 1's tracer downloads without a listing; the listing and the decision arrive in Task 2, as the plan splits them.
- The plan's "removes the row" for cancel is the existing behaviour of `fulfilPromise` on cancellation; no change to SFTPTransfers was needed, so 23-08's job control is used as is.
- The Esc test synthesises a key event through `NSApplication.shared.sendEvent`, since `NSApp` is nil in the test process.

**Total deviations:** 0 auto-fixed bugs; the adjustments above. **Impact:** no scope change.

## Issues Encountered

- `NSEvent` is not `Sendable`, so the Esc monitor decides inside `MainActor.assumeIsolated` and returns the event outside it.
- First Esc test run crashed on `NSApp.sendEvent` (nil `NSApp` in tests); fixed with `NSApplication.shared`.

## Authentication Gates

None.

## Known Stubs

None.

## Known limits

- A failed listing (server down) or a folder gives no message; the preview just does not open. Only the 50 MB case speaks, as UI-SPEC section 11 says.
- Esc only cancels while a preview download runs; once the panel is open, Esc closes it the usual way.
- The size limit uses the listing's size, so a file that grows after the listing is still downloaded in full.
- The live UI (real panel, row Cancel button, status bar notice) is not driven in the running app here since a real server is needed and Remote Login stays off. Owed to the 23-13 manual pass.

## Owed at the end of the phase

CHANGELOG, `### User Changelog`, the website Features catalog and the What's New sheet are not changed here; plan 23-15 owns them. User-facing behaviour to cover then: Quick Look on server files (Space), the Preparing preview row, the 50 MB limit notice, and cancel by Space, Esc or the row. No Help change: no mouse binding was added.

## Next Phase Readiness

Ready for 23-13. Preview copies are cleared with the edit cache on quit (`RemoteEditCache.clear()`), so nothing extra is needed in the quit path.

## Self-Check: PASSED

- Files: QuickLookCoordinator.swift, RemoteEditCache.swift, RemoteEditTests.swift all present and modified.
- Commits `72b92d8` and `27559a8` are on main.
- `swift build`, `swift build --disable-default-traits` and `swift test` (539 XCTest, 75 swift-testing) pass.
