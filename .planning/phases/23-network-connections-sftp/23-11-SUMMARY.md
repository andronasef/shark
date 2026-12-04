---
phase: 23-network-connections-sftp
plan: 11
subsystem: sftp-remote-edit
tags: [sftp, edit, upload, conflict, FSEvents, quit-warning]

requires:
  - phase: 23-04
    provides: SFTPConnections.ensureConnected and connection states
  - phase: 23-08
    provides: TransferOperation rows, SFTPTransfers jobs, RemoteFailure.transferReason
  - phase: 23-10
    provides: SFTPTransfers.fulfilPromise (the download job reused for the Opening row)
provides:
  - "RemoteEditCache: per-session 0700 edit cache, FSEvents watch, 400 ms debounce, one upload per file with one queued, conflict check, Not uploaded rows, retryPending(for:), quitPrompt, clear"
  - "EditConflict and EditBaseline: the pure minute-resolution mtime plus size conflict rule"
  - "SFTPTransfers.notice, post(notice:seconds:), adopt/drop for rows owned by another engine, cancelDownloads(), and a title parameter on fulfilPromise"
  - "TransferOperation.Phase.notUploaded with showCopy and discard actions; status bar shows the unsent count and the 3 s saved notice"
  - "AppDelegate.applicationShouldTerminate"
affects: [23-12, 23-13, 23-14, 23-15]

actuals:
  tokens: 15100
  tasks: 3
  commits: 3

tech-stack:
  added: []
  patterns:
    - "A fetch lands in a staging file beside the copy and replaces it only once whole, so a failed fetch costs nothing"
    - "A change event is a save only if the copy's mtime and size differ from the last synced state"
    - "Test seams for alerts are stored closures (confirmConflict, confirmDiscard); the real NSAlert is the default"

key-files:
  created:
    - Sources/Shark/Services/SFTP/RemoteEditCache.swift
    - Tests/SharkTests/RemoteEditTests.swift
  modified:
    - Sources/Shark/Services/SFTP/SFTPTransfers.swift
    - Sources/Shark/Services/SFTP/SFTPConnections.swift
    - Sources/Shark/Views/Directory/TransferStatusView.swift
    - Sources/Shark/Views/Directory/DirectoryView.swift
    - Sources/Shark/Services/RecentItems.swift
    - Sources/Shark/SharkApp.swift
    - Tests/SharkTests/RecentItemsTests.swift
    - Sources/Shark/Resources/*.lproj/Localizable.strings (all 8)

key-decisions:
  - "A copy that holds an edit the server does not have (Keep Server Copy, or a Not uploaded row) is opened as it is on the next open, never refetched: a refetch would destroy the edit."
  - "Keep Server Copy sets the copy's synced state to what it is now, so a touch without a save is ignored, but leaves the baseline, so the next real save asks again."
  - "Entering connected retries pending uploads when the state was not connected before, and always after a real reconnect, so a master that died while the state still said connected also retries."
  - "Not uploaded rows are counted in the status bar apart from other rows; the count shows even when nothing else qualifies."

patterns-established:
  - "Rows owned by another engine join Transfers through SFTPTransfers.adopt and drop"

requirements-completed: []

coverage:
  - id: E1
    description: "Opening a remote file fetches a fresh copy into a 0700 folder, shows an Opening row, launches the local URL, and does not upload the fetch itself; a second open fetches the server's current bytes"
    requirement: SFTP-04
    verification:
      - kind: integration
        ref: "Tests/SharkTests/RemoteEditTests.swift#testSaveUploads"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/RemoteEditTests.swift#testOpeningAgainFetchesTheServersCurrentBytes"
        status: pass
    human_judgment: false
  - id: E2
    description: "Saving the copy uploads it within seconds and the status bar notice reads Uploaded “name” for 3 s; remote files never enter Recents"
    requirement: SFTP-04
    verification:
      - kind: integration
        ref: "Tests/SharkTests/RemoteEditTests.swift#testSaveUploads"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/RecentItemsTests.swift#testServerFilesAreNotRecorded"
        status: pass
    human_judgment: false
  - id: E3
    description: "The conflict rule (same minute, same size is no conflict; next minute, different size or a missing file is) and the prompt flow: Keep Server Copy leaves the server alone and asks again; Overwrite uploads and then stops asking"
    requirement: SFTP-04
    verification:
      - kind: unit
        ref: "Tests/SharkTests/RemoteEditTests.swift (EditConflictTests, 4 cases)"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/RemoteEditTests.swift#testConflictKeepAndOverwrite"
        status: pass
    human_judgment: false
  - id: E4
    description: "A save while the server is down becomes a Not uploaded row with a plain reason, is counted as pending, retries by itself on reconnect; Discard asks, then removes the copy and row and leaves the server file as it was"
    requirement: SFTP-04
    verification:
      - kind: integration
        ref: "Tests/SharkTests/RemoteEditTests.swift#testNotUploadedRetriesOnReconnect"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/RemoteEditTests.swift#testDiscardRemovesCopy"
        status: pass
    human_judgment: false
  - id: E5
    description: "The quit alert text for 0, 1 and several pending edits, and clearing the session folder"
    requirement: SFTP-04
    verification:
      - kind: unit
        ref: "Tests/SharkTests/RemoteEditTests.swift#testQuitPromptNamesHowManyFilesAreUnsent"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/RemoteEditTests.swift#testClearRemovesCache"
        status: pass
    human_judgment: false
  - id: E6
    description: "In the running app: double-click, Open and Open Selected on a remote file open it in its default app; the real conflict and discard alerts, the Not uploaded popover row and status bar count, and the quit alert (Cancel default, Quit Anyway destructive) look and behave as UI-SPEC sections 9 and 10 say"
    requirement: SFTP-04
    verification: []
    human_judgment: true
    rationale: "The alerts, popover and quit are real AppKit UI with no unit seam, and checking them needs a live server (Remote Login stays off here). The state behind each is tested through the confirm closures; the live pass is owed to the 23-13 manual check."

duration: 9min
completed: 2026-12-04
status: complete
commits: 3
plan_head_before: 823cc5d7f8555735fd27de758965dabb6c8a60c8
plan_head_after: 55638dfd2133ca6cf87263d4e75893c628a013f1
---

# Phase 23 Plan 11: Open remote files and upload saves Summary

Remote files open in their default Mac app from a private per-session cache and every save uploads back, with a conflict check against the server's copy, visible Not uploaded rows that retry on reconnect, and a quit warning while edits are unsent.

## Performance

- **Duration:** about 9 min (start 2026-12-04T10:13Z, end 10:22Z)
- **Tasks:** 3 of 3 (Task 1 tracer, Tasks 2 and 3 tdd)
- **Files:** 17 changed (785 insertions, 11 deletions), 2 new
- **Tests:** `swift test` runs 533 XCTest tests (4 skipped, 0 failures) and 75 swift-testing tests, up from 521 XCTest after 23-10. `swift build` and `swift build --disable-default-traits` are green.

## Accomplishments

- Tracer: `testSaveUploads` opens a file on the throwaway sshd, checks the cache folder is 0700 and that the fetch alone uploads nothing, writes new bytes and sees the server change plus the Uploaded notice. The tracer gate (automated-only verify, end-of-phase mode) re-ran green before expanding.
- `RemoteEditCache` fetches into a staging file and swaps it in whole, watches the folder with `FSEventsWatcher`, debounces 400 ms, ignores events whose mtime and size equal the last synced state, and runs at most one upload per file with one queued follow-up (T-23-31, T-23-34).
- Before each upload a fresh listing is checked by `EditConflict`; Keep Server Copy is the default button and leaves the baseline, Overwrite uploads and refreshes it. Alerts of one save burst queue through one chain (T-23-32).
- A failed upload becomes a `.notUploaded(reason)` row with Retry, Show Copy and Discard; the status bar shows the orange glyph and "%d not uploaded" even when nothing else runs. `SFTPConnections.ensureConnected` calls `retryPending(for:)` on a reconnect.
- `applicationShouldTerminate` warns while any upload runs or waits (Cancel default, Quit Anyway destructive), cancels running downloads, and clears the cache (T-23-33). Open Selected, double-click and the Open menu all reach the cache; none touches Recents or the Photo Viewer.

## Task Commits

1. **Task 1 (tracer): open remote files and upload saves** - `d0cebd1` (feat)
2. **Task 2: edit conflicts and pending uploads** - `2fd4acc` (feat)
3. **Task 3: warn before quitting with unsent edits** - `55638df` (feat)

## Decisions Made

See `key-decisions` above.

## Deviations from Plan

### Adjustments to the plan's wording

- `clear()` is in Task 1, not Task 3, because the tests' tearDown needs it from the first test; Task 3 adds the quit wiring and its test.
- A copy that holds an edit the server does not have is opened as it is, not only for a Not uploaded row: the plan only named that case, but Keep Server Copy leaves the same kind of edit and a refetch would silently destroy it, against the alert's own promise ("Your version stays on this Mac until you quit"). Documented under key-decisions.
- The test checks the notice against `L10n.format("Uploaded “%@”", L10n.literal(name))`, because every title and notice isolates the file name for right-to-left languages; the plan's plain string would differ by two invisible marks.
- Open Selected on a link to a server folder goes through `openRemoteSymlink` first, as double-click does, so it navigates instead of trying to fetch a folder as a file.
- The "%d not uploaded" and the plural quit body are plain `.strings` keys with `%d`; the stringsdict plurals belong to 23-14, as the plan says.

**Total deviations:** 0 auto-fixed bugs; the adjustments above. **Impact:** no scope change.

## Issues Encountered

- `#if Sparkle` cannot split an `if ... else if` chain; Open Selected now checks the remote case in its own `if` before the chain.
- `testSaveUploads` first failed because the Uploaded notice of an earlier test was still showing (3 s); it now compares against its own file's notice.

## Authentication Gates

None.

## Known Stubs

None.

## Known limits

- The conflict alert has no Esc binding: NSAlert only maps Esc to a button titled Cancel, and Keep Server Copy must stay the default button. Esc does nothing, which is safe (never destructive). The plan asked for Keep Server Copy to answer Esc.
- Baseline and conflict checks use the listing's own entry, so a symbolic link to a file is compared by the link, not its target.
- Edit uploads do not take a turn under the per-server transfer limit; they are one file each and run at most one per file.
- The live UI (alerts, popover row, status bar, quit alert) is not driven in the real app here, since a real server is needed and Remote Login stays off; the state behind each is tested through the confirm closures. This is owed to the 23-13 manual pass.

## Owed at the end of the phase

CHANGELOG, `### User Changelog`, the website Features catalog, DESIGN.md and the What's New sheet are not changed here; plan 23-15 owns them. User-facing behaviour to cover then: open a remote file in its app and save to upload, the conflict alert, Not uploaded rows with Retry, Show Copy and Discard, and the quit warning. No Help change was needed: no mouse binding was added (double-click on a file already opens it).

## Next Phase Readiness

Ready for 23-12. `SFTPTransfers.post(notice:seconds:)` and `fulfilPromise(..., title:)` are ready for Quick Look's "Preparing preview" fetch and its 5 s size notice.

## Self-Check: PASSED
