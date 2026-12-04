---
phase: 23-network-connections-sftp
plan: 10
subsystem: sftp-drag-and-drop
tags: [sftp, drag-drop, file-promise, NSFilePromiseProvider, Transferable, pasteboard]

requires:
  - phase: 23-05
    provides: canonical sftp URLs, NavigationState.isRemote, FileItem.isRemote
  - phase: 23-08
    provides: SFTPTransfers.run, the per-server limiter, download progress, TransferOperation rows
  - phase: 23-09
    provides: remote edits that share the same pane refresh path
provides:
  - "FileDragSelection: sftp-aware normalized and changesNothing, plus dropMode(_:into:option:command:sameVolume:) and dropsIntoItself"
  - "NavigationState.drop takes its mode from FileDragSelection.dropMode; acceptDrop declines a server folder dropped into itself"
  - "RemoteDrag.swift: UTType.sharkRemoteItem, RemoteItemPayload, DroppedURL (Transferable), RemoteFilePromiseProvider and its delegate, View.fileDropDestination"
  - "SFTPTransfers.fulfilPromise(_:isDirectory:to:)"
  - "SFTPConnections.knows(_:) for refusing drags that name an unknown server"
  - "Help window lines for server drags (direct download build only)"
affects: [23-11, 23-13, 23-15]

actuals:
  tokens: 38000
  tasks: 3
  commits: 3

tech-stack:
  added: []
  patterns:
    - "One pure function (FileDragSelection.dropMode) decides copy or move for every drop; server rules never call isSameVolume"
    - "A server drag writes a file promise plus its own pasteboard type, never an NSURL and never public.url"
    - "Every drop site goes through View.fileDropDestination, so the App Store build keeps plain URL.self"

key-files:
  created:
    - Sources/Shark/Views/Directory/RemoteDrag.swift
  modified:
    - Sources/Shark/Services/FileDragSelection.swift
    - Sources/Shark/State/NavigationState.swift
    - Sources/Shark/Views/Help/HelpView.swift
    - Sources/Shark/Views/Directory/FileDragSource.swift
    - Sources/Shark/Services/SFTP/SFTPTransfers.swift
    - Sources/Shark/Services/SFTP/SFTPConnections.swift
    - Resources/Info.plist
    - Sources/Shark/Views/Directory/DirectoryView.swift
    - Sources/Shark/Views/Directory/IconsGridView.swift
    - Sources/Shark/Views/Directory/DetailsTableView.swift
    - Sources/Shark/Views/Directory/MillerColumnsView.swift
    - Sources/Shark/Views/Navigation/BreadcrumbBarView.swift
    - Tests/SharkTests/FileDragSelectionTests.swift
    - Tests/SharkTests/SFTPTransferTests.swift
    - Sources/Shark/Resources/*.lproj/Localizable.strings (all 8)

key-decisions:
  - "Dropping into a pane copies between the Mac and a server, moves inside one server, and copies across servers; option forces a copy and command a move, everywhere."
  - "A server drag outside the app offers copy only (set per drag from the source), so no other app's drop can remove a server item."
  - "In-app server items travel as org.shark.remote-item next to the promise; DroppedURL decodes one only for a server the user has connected to or saved (SFTPConnections.knows)."
  - "A failed promise leaves a failed Downloading row to dismiss, with no Retry: the drop that asked for it is over."

patterns-established:
  - "RemoteFilePromiseProvider is built with a convenience init: NSFilePromiseProvider's designated init calls init() on the subclass, so a custom designated init traps at runtime."

requirements-completed: []

coverage:
  - id: D1
    description: "Dropping Mac files onto a server folder uploads a copy and leaves the originals; dropping inside one server moves on the server; dropping into its own folder or a folder into itself is declined"
    requirement: SFTP-03
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testDropUploadsIntoRemotePane"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testDropInsideServerMoves"
        status: pass
    human_judgment: false
  - id: D2
    description: "The drop mode, nothing-changes and into-itself rules for Mac and server URLs, with server plus path keys so one path on two servers is never confused"
    requirement: SFTP-03
    verification:
      - kind: unit
        ref: "Tests/SharkTests/FileDragSelectionTests.swift (serverURLsAreKeptCanonicalisedAndDeduplicated, serverDropsCopyBetweenMacAndServerAndMoveInsideOne, serverDropBackIntoItsFolderChangesNothingWithoutResolvingSymlinks, aServerFolderCannotBeDroppedIntoItself, macDropsMoveWithinAVolumeAndCopyAcrossVolumes)"
        status: pass
    human_judgment: false
  - id: D3
    description: "A server item drags out as a file promise that downloads identical bytes (file) or the whole tree (folder) and leaves no partial file when the item is missing; the pasteboard carries the in-app type and no public.url"
    requirement: SFTP-03
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testPromiseDownloadsFile"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testPromiseDownloadsFolder"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testPromiseMissingFileCleansUp"
        status: pass
    human_judgment: false
  - id: D4
    description: "A drag from another app can only name a server the user has connected to or saved"
    requirement: SFTP-03
    verification:
      - kind: unit
        ref: "Tests/SharkTests/SFTPTransferTests.swift#testOnlyKnownServersAreAcceptedFromADrag"
        status: pass
    human_judgment: false
  - id: D5
    description: "In the running app: drag a remote file onto a local pane (a copy downloads), onto a Finder window (a copy downloads with a Downloading row and the original stays), and command-drag a Mac file onto a server (it moves); the drag cursor and every drop site (grid, details, columns, breadcrumb, row) take server items"
    requirement: SFTP-03
    verification: []
    human_judgment: true
    rationale: "Real AppKit drag sessions and a Finder drop target have no unit seam, and scripts/run.sh re-signs and relaunches Shark, which can raise privacy prompts. Build and the promise delegate path are tested; the live drag is left to the 23-13 manual pass."

duration: 15min
completed: 2026-12-04
status: complete
commits: 3
plan_head_before: 1fed012e5f37a4c046014e4f12cfa3ed2a647858
plan_head_after: 86a3174ccd0e27eb631d8378b722b92cdc4d2e9a
---

# Phase 23 Plan 10: Drag and drop to, from and within servers Summary

Dragging files copies between this Mac and a server, moves inside one server, and drags server items out to Finder as file promises that download on drop, all through one pure drop-mode function and one drop-site helper.

## Performance

- **Duration:** about 15 min
- **Completed:** 2026-12-04
- **Tasks:** 3 of 3 (Task 1 tracer, Task 2 tdd, Task 3 build and wiring)
- **Files:** 23 changed (523 insertions, 25 deletions), 1 new source file
- **Tests:** `swift test` runs 521 XCTest tests (4 skipped, 0 failures) and 75 swift-testing tests, up from 508 XCTest after 23-08. `swift build` and `swift build --disable-default-traits` are green.

## Accomplishments

- Tracer: `testDropUploadsIntoRemotePane` drops a Mac file onto a server pane through `NavigationState.drop` and checks identical bytes, the local file left in place, and `testDropInsideServerMoves` moves a server file into a sibling folder. The tracer gate (automated-only verify, end-of-phase mode) re-ran green before expanding.
- `FileDragSelection` keeps sftp URLs, canonicalises them through `SFTPLocation`, and keys ancestor checks on server plus path. `dropMode` replaces the inline volume test in `NavigationState.drop`; server rules return before `isSameVolume` could see an sftp URL. `changesNothing` compares server and path without resolving symlinks, and `dropsIntoItself` stops `/a` into `/a/b` while allowing `/ab`.
- `RemoteFilePromiseProvider` offers a file promise plus `org.shark.remote-item`, never `public.url`. `SFTPTransfers.fulfilPromise` writes to exactly the promised URL with the shared Downloading row, the per-server limit, a determinate bar for files, Cancel, and cleanup of any partial file or folder.
- Drags that leave the app are copy-only for server items (T-23-29). `DroppedURL` imports a remote item only for a server in `SFTPConnections` or `SavedServers` (T-23-30).
- All six pane, row and path-segment drop sites use `fileDropDestination`; sidebar, tab, AirDrop and Favorites targets keep `URL.self`.
- The Help window lists the three server drag bindings, empty in the App Store build.

## Task Commits

1. **Task 1 (tracer): drop files onto servers** - `f8b53f7` (feat)
2. **Task 2: drag server items out to Finder** - `833aeeb` (feat)
3. **Task 3: drop server items between panes** - `86a3174` (feat)

## Decisions Made

See `key-decisions` above.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] RemoteFilePromiseProvider uses a convenience init**
- **Found during:** Task 2
- **Issue:** with a custom designated init, `NSFilePromiseProvider.init(fileType:delegate:)` calls `init()` on the subclass and the app traps ("Use of unimplemented initializer init()").
- **Fix:** stored properties are optional with defaults and `init(location:isDirectory:)` is a convenience init that sets them after `super`'s designated init.
- **Files modified:** Sources/Shark/Views/Directory/RemoteDrag.swift
- **Commit:** `833aeeb`

### Adjustments to the plan's wording

- `FileDragNSView` takes `directories: ([URL]) -> Set<URL>` instead of `isDirectory: (URL) -> Bool`, so a large mixed drag is one pass over the listing rather than one scan per URL.
- `DroppedURL` imports in-app items through `DataRepresentation` rather than `CodableRepresentation`, because the trust check on the server needs a transform at decode time.
- The six drop sites call the `fileDropDestination` helper (the plan's allowed alternative) instead of naming `DroppedURL.self` at each site; `DirectoryView.swift` carries a comment naming it.
- The Help bindings sit after the local "Drag onto a folder" line, as the first sentence of the plan asks, rather than appended at the end of the zone.
- The promise tests use a checked continuation around the delegate's completion handler in place of an `XCTestExpectation`.
- All 6 new Help strings are in all 8 `Localizable.strings`.

**Total deviations:** 1 auto-fixed (Rule 3), plus the wording adjustments above. **Impact:** no scope change.

## Issues Encountered

- The first `testDropInsideServerMoves` called `acceptDrop` (which starts its own move) and then `drop`, so the second move failed; the test now calls only `drop` and checks that `acceptDrop` declines afterwards.
- A promise failure test read the first Transfers row, which was left over from an earlier test; it now reads the last.

## Authentication Gates

None.

## Known Stubs

None.

## Known limits

- The live drags (to a Finder window, between two panes, command-drag) are not run in the real app here; this is the human-check owed to the 23-13 manual pass. Only the delegate path and the drop path are covered by tests.
- The drag cursor follows the existing `DragOperationPatcher` rule: move by default, copy with option, and never an operation the source does not offer. Inside Shark a Mac to server drag therefore shows the move cursor while the transfer is a copy; the outside-app drag shows copy because the mask is copy-only.
- A Finder drop shows the Downloading row only while the drop runs; a failed one stays as a failed row with Dismiss and no Retry.

## Owed at the end of the phase

CHANGELOG, `### User Changelog`, the website Features catalog, DESIGN.md and the What's New sheet are not changed here; plan 23-15 owns them. Help (`MouseHelp.zones`) is updated in this plan because AGENTS.md requires it with a binding. User-facing behaviour to cover then: drag between Mac and servers, drag inside a server, and drag server items out to Finder.

## Next Phase Readiness

Ready for 23-11. Drops already refresh the pane through `NavigationState.drop`, and server items drag out with their own pasteboard type for anything later that needs an in-app server drag.

## Self-Check: PASSED
