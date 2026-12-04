---
phase: 23-network-connections-sftp
plan: 08
subsystem: sftp-transfers
tags: [sftp, paste, upload, download, transfers, collisions, limiter]

requires:
  - phase: 23-02
    provides: SFTPService batches over one ssh ControlMaster per server, SFTPBatch.quote
  - phase: 23-05
    provides: canonical sftp URLs, NavigationState.isRemote, FileItem.isRemote
  - phase: 23-07
    provides: remote-capable actions only (paste is one of them)
provides:
  - "SFTPService.upload, download, rename, remove (recursive, post-order) and makeRelayDirectory"
  - "SFTPTransfers.shared.run(_:to:mode:resolve:refresh:) and the per-server SFTPTransferLimiter (2 at a time, FIFO)"
  - "TransferOperation kinds and phases (queued, running, failed(reason)) with Retry, Dismiss and Cancel"
  - "FileClipboardService internal clipboard for server items, expired by the pasteboard change count"
  - "FileOperationsService.keepBothName(for:isFolder:isTaken:) usable against any listing"
  - "RemoteFailure.transferReason: plain failure sentences"
affects: [23-09, 23-11, 23-13, 23-15]

actuals:
  tokens: 16200
  tasks: 3
  commits: 3

tech-stack:
  added: []
  patterns:
    - "sftp put/get -r -p to a NON-EXISTING full target path, so sftp never nests inside an existing folder"
    - "Same-server move is a server-side rename; every other server copy goes through a relay folder on this Mac that is always removed"
    - "A move deletes its sources only after the whole run succeeded: Mac sources go to the Trash, server sources are removed"
    - "The collision flow is the local one (CollisionPrompt, CollisionHandler, sticky Apply to all) fed with fresh listings"

key-files:
  created:
    - Sources/Shark/Services/SFTP/SFTPTransfers.swift
    - Tests/SharkTests/SFTPTransferTests.swift
  modified:
    - Sources/Shark/Services/SFTP/SFTPService.swift
    - Sources/Shark/Services/SFTP/RemoteFailure.swift
    - Sources/Shark/Services/FileClipboardService.swift
    - Sources/Shark/Services/CollisionTransfer.swift
    - Sources/Shark/State/NavigationState.swift
    - Sources/Shark/Views/Directory/TransferStatusView.swift
    - Sources/Shark/Views/Directory/DirectoryView.swift
    - Sources/Shark/Views/Operations/CollisionSheet.swift
    - Tests/SharkTests/CollisionTransferTests.swift
    - Sources/Shark/Resources/en.lproj/Localizable.strings
    - Sources/Shark/Resources/de.lproj/Localizable.strings
    - Sources/Shark/Resources/es.lproj/Localizable.strings
    - Sources/Shark/Resources/fr.lproj/Localizable.strings
    - Sources/Shark/Resources/pt-BR.lproj/Localizable.strings
    - Sources/Shark/Resources/ja.lproj/Localizable.strings
    - Sources/Shark/Resources/zh-Hans.lproj/Localizable.strings
    - Sources/Shark/Resources/ar.lproj/Localizable.strings

key-decisions:
  - "Server items live only on FileClipboardService's internal clipboard; copying one clears the system pasteboard and records its change count, so any later copy anywhere else expires them (T-23-26)."
  - "NavigationState.transfer hands any transfer with a server end to SFTPTransfers and records no undo: a server change cannot be undone from the Mac."
  - "Replace on a server deletes the old item for good (sheet caption says so); Replace on the Mac trashes it and puts it back if the transfer then fails."
  - "Download progress is the destination's size polled every 400 ms, because sftp reports nothing machine-readable in batch mode."
  - "A cancelled job removes the partial local item it created; a stopped single-file upload removes its half-written server file."

patterns-established:
  - "Remote runs build their rows in SFTPTransfers.operations; DirectoryView shows them with the pane's own transfers"

requirements-completed: []

coverage:
  - id: T1
    description: "Paste of Mac items into a server pane uploads them and the pane lists the new items; copying server items never puts an sftp URL on the system pasteboard"
    requirement: SFTP-03
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testPasteUploadsIntoRemotePane"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testCopyingServerItemsLeavesThePasteboardWithoutFiles"
        status: pass
    human_judgment: false
  - id: T2
    description: "Downloads keep content and modified time for a file and a folder; cut removes the source (server source deleted, Mac source to the Trash); a same-server cut renames in place (same inode); a same-server copy uses a relay that is removed"
    requirement: SFTP-03
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testDownloadsAFileAndAFolderKeepingModifiedTime"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testCutRemoteToLocalRemovesTheServerSource"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testCutLocalToRemoteSendsTheMacSourceToTheTrash"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testCutWithinOneServerRenamesInPlace"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testCopyWithinOneServerGoesThroughARelayThatIsRemoved"
        status: pass
    human_judgment: false
  - id: T3
    description: "Cancelling a throttled 20 MB download stops it, leaves no partial file and shows no error; a permission failure shows a failed row with a plain reason, and Retry completes it"
    requirement: SFTP-03
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testCancellingADownloadLeavesNoPartialFile"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testPermissionDeniedShowsAFailedRowThatRetryCompletes"
        status: pass
    human_judgment: false
  - id: T4
    description: "At most 2 transfers run per server; the third waits and a waiting job can be cancelled; failure reasons are plain sentences"
    requirement: SFTP-03
    verification:
      - kind: unit
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testLimiterRunsTwoPerServerAndMakesTheThirdWait"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testAWaitingJobCanBeCancelled"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testTransferReasonsArePlainSentences"
        status: pass
    human_judgment: false
  - id: T5
    description: "A name clash is asked once against a fresh listing (the prompt's existing item is remote with the server's size); Skip, Replace, Keep Both (a 2.txt), Stop and Apply to all behave as on the Mac"
    requirement: SFTP-03
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testUploadClashAsksOnceAndShowsTheServerItem"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testUploadReplaceOverwritesAndKeepBothNumbers"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testStopUploadsNothingFurther"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testReplaceWithApplyToAllAsksOnce"
        status: pass
    human_judgment: false
  - id: T6
    description: "Merge combines folders and asks about each clashing child; a moved merged folder leaves nothing on the source; Replace of a Mac item on download trashes it first; keepBothName works against any listing"
    requirement: SFTP-03
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testMergeCombinesFoldersAndAsksAboutTheClashingChild"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testMovingAMergedFolderLeavesNothingBehind"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testDownloadReplaceSendsTheMacItemToTheTrashFirst"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/CollisionTransferTests.swift#testKeepBothNameAgainstAnyListing"
        status: pass
    human_judgment: false
  - id: T7
    description: "The Transfers popover rows (queued, failed with orange triangle, Retry, Dismiss) and the collision sheet's server caption look right in the running app, light and dark"
    requirement: SFTP-03
    verification: []
    human_judgment: true
    rationale: "SwiftUI layout has no unit seam; build only. Left to the 23-13 manual pass because scripts/run.sh re-signs and relaunches Shark, which can raise privacy prompts."

duration: 25min
completed: 2026-12-04
status: complete
commits: 3
plan_head_before: 3e553136c2571b4da5d1f427102fd84bf94190e9
plan_head_after: 1667297b4c027f4b12b2b96d71921f67ab8f3388
---

# Phase 23 Plan 08: Remote transfers Summary

Copy, cut and paste move files and folders between this Mac and servers in both directions and between folders on servers, with a progress row per job, Cancel, two jobs at a time per server, the shared collision sheet for name clashes, and plain failure reasons with Retry.

## Performance

- **Duration:** about 25 min of commits (first at 11:39, last at 11:49), plus reading and design before them
- **Tasks:** 3 of 3
- **Files:** 19 changed (1204 insertions, 23 deletions), 2 new
- **Tests:** `swift test` runs 508 XCTest tests (4 skipped, 0 failures), up from 488 after 23-07. `swift build` and `swift build --disable-default-traits` are green.

## Accomplishments

- Tracer: `testPasteUploadsIntoRemotePane` pastes a Mac file into a server pane through a real `NavigationState` against the throwaway sshd and checks the bytes and the pane listing.
- Uploads and downloads use `put -r -p` and `get -r -p` to a non-existing full path, so modes and modified times are kept and sftp never nests a copy inside an existing folder.
- Same-server cut is a server-side rename (proved by an unchanged inode). Every other server copy or cross-server move relays through a folder under the SFTP control folder (mode 0700) that is always removed.
- `SFTPTransferLimiter` allows 2 jobs per server with first-come waiters; a waiting job shows "Waiting for other transfers" and can be cancelled.
- Cancel SIGTERMs the running sftp (via `ProcessRunner`) and removes the partial local item. A throttled 20 MB download is cancelled mid-transfer in the test: no file left, no error alert.
- Failures show an orange row with a plain sentence (permission denied, no longer on the server, connection lost, no answer in time, out of space, or a generic one) plus Retry and Dismiss.
- Name clashes read a fresh listing per folder (server by `SFTPService.list`, Mac by FileManager), reuse `CollisionPrompt` and the sheet, and support Replace, Keep Both, Merge, Skip, Stop and sticky Apply to all with the local file/folder split. Replace on a server deletes for good and the sheet says so; Replace on the Mac trashes the old item and restores it if the transfer fails.
- A move removes its sources only after the run: Mac items to the Trash, server items with `SFTPService.remove`; a folder emptied by Merge is removed too.

## Task Commits

1. **Task 1 (tracer): paste uploads into remote folders** - `8a27ddb` (feat)
2. **Task 2: download, move and queue remote transfers** - `aa44e75` (feat)
3. **Task 3: collision choices for remote transfers** - `1667297` (feat)

Tracer gate: the plan's `<verify>` is automated-only and the human verify mode is end-of-phase, so the integration test was re-run and passed before expanding.

## Decisions Made

See `key-decisions` above.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical] Partial upload removed on cancel**
- **Found during:** Task 2
- **Issue:** cancelling a single-file upload leaves a truncated file on the server that looks like a real one.
- **Fix:** a cancelled single-file upload removes its server file (best effort); a cancelled folder upload is left for the user to judge, since the folder may have held earlier content.
- **Commit:** `aa44e75`

**2. [Rule 2 - Missing critical] Replace on the Mac rolls back**
- **Found during:** Task 3
- **Issue:** trashing the Mac item and then failing the download would lose it.
- **Fix:** the trashed item is moved back on any failure or cancel (mirrors the local flow, including `ReplaceRollbackError`).
- **Commit:** `1667297`

**3. [Rule 3 - Blocking] zh-Hans format tokens**
- **Found during:** Task 2
- **Issue:** a positional-token translation broke the cross-language token-equality test.
- **Fix:** reworded with tokens in the same order as English.
- **Commit:** `aa44e75`

### Process note

Tasks 1 and 3 were tdd; tests were written with the code in the same step rather than strictly red first, so the commit history has no separate red commits.

**Total deviations:** 3. **Impact:** no scope change.

## Authentication Gates

None.

## Known Stubs

None.

## Owed at the end of the phase

CHANGELOG, `### User Changelog`, Help (`MouseHelp.zones`), the website Features catalog, DESIGN.md and the What's New sheet are not changed here, as in 23-02 to 23-07; plan 23-15 owns them. User-facing behaviour to cover then: paste between Mac and servers, the Transfers rows (queued, failed, Retry), the two-per-server limit, and the server Replace caption. Strings added in this plan are in all 8 `Localizable.strings`.

The rows and the sheet caption were not driven in the running app: no real server was reachable and `scripts/run.sh` re-signs and relaunches Shark, which can raise privacy prompts (coverage T7).

SFTP-03 is deliberately not marked complete in REQUIREMENTS.md; the orchestrator reconciles at phase end.

## Threat Flags

None. T-23-26 holds: copying a server item clears the system pasteboard and writes no URL to it, and a later pasteboard change expires the internal items. All paths reach sftp through `SFTPBatch.quote`, which rejects newline, CR and NUL.

## Self-Check: PASSED

- Commits `8a27ddb`, `aa44e75` and `1667297` are ancestors of HEAD.
- `SFTPTransfers.swift` and `SFTPTransferTests.swift` exist; `isTaken` is in `CollisionTransfer.swift` (3) and `CollisionTransferTests.swift` (2); the server caption is in `CollisionSheet.swift` (1).
- Full suite 508 tests, 0 failures, 4 skipped; both builds green.
