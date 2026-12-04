---
phase: 23-network-connections-sftp
plan: 07
subsystem: sftp-remote-actions
tags: [sftp, inspector, search, context-menu, menu-bar, command-palette]

requires:
  - phase: 23-05
    provides: NavigationState.isRemote, FileItem.isRemote, canonical remote URLs
  - phase: 23-06
    provides: remote TerminalMenuItems, remote panes without watcher or hover preview
provides:
  - "FileMetadata(remote:) and internal MetadataExtractor.symbolicPermissions(mode:isDir:)"
  - "Read-only remote branch in InspectorPanelView (no tags, Get Info extras, checksum, Created or Accessed)"
  - "searchScope held at .folder while a pane is on a server, restored on leaving; FinderSearchField.wideScopes"
  - "Remote-gated item and empty-space context menus, menu bar and command palette; trashSelected is a no-op on a server pane"
affects: [23-08, 23-09, 23-11, 23-13]

actuals:
  tokens: 4946
  tasks: 3
  commits: 3

tech-stack:
  added: []
  patterns:
    - "One choke point for a rule every caller must obey: the search scope is pinned in searchScope's didSet and in currentURL's didSet, not at each call site"
    - "Unsupported actions are left out of the menu (hidden, not disabled), so they also lose their shortcut"

key-files:
  created: []
  modified:
    - Sources/Shark/Models/FileMetadata.swift
    - Sources/Shark/Services/MetadataExtractor.swift
    - Sources/Shark/Views/Inspector/InspectorPanelView.swift
    - Sources/Shark/State/NavigationState.swift
    - Sources/Shark/Views/Navigation/FinderChromeView.swift
    - Sources/Shark/Views/ContentView.swift
    - Sources/Shark/Views/Directory/DirectoryView.swift
    - Sources/Shark/SharkApp.swift
    - Sources/Shark/Services/CommandPaletteService.swift
    - Tests/SharkTests/SFTPIntegrationTests.swift
    - Tests/SharkTests/NavigationStateTests.swift
    - Tests/SharkTests/CommandPaletteAndKeyboardTests.swift

key-decisions:
  - "The scope pin lives in searchScope.didSet (reverts anything but .folder on a server pane) and in currentURL.didSet (sets .folder on arriving, clears the filter and sets .standard on leaving), so navigateTo, Back, Forward and home resolution are all covered with no per-caller code."
  - "Leaving a server clears the typed filter: otherwise the name typed on the server would start a Spotlight search in the local folder."
  - "The remote item menu is a separate remoteContextMenu next to localContextMenu, instead of a condition on every local line; the empty-space menu is gated inline because most of it is shared."
  - "Rename is offered for a single remote item only; Batch Rename is hidden."

patterns-established:
  - "NavigationState.isRemote is the only test views and commands use to hide a local-only action"

requirements-completed: [SFTP-02]

coverage:
  - id: D1
    description: "The Inspector model for a listed server file carries its real name, size, permissions and modified time, with no created or accessed date"
    requirement: SFTP-02
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testInspectorMetadataFromListing"
        status: pass
    human_judgment: false
  - id: D2
    description: "A server pane filters the current folder only: any other scope is refused, leaving the server restores the standard scope and drops the typed filter, a local pane is unchanged"
    requirement: SFTP-02
    verification:
      - kind: unit
        ref: "Tests/SharkTests/NavigationStateTests.swift#testRemotePaneSearchesTheCurrentFolderOnly"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/NavigationStateTests.swift#testLeavingTheServerRestoresTheNormalSearchScope"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/NavigationStateTests.swift#testLeavingTheServerWithBackRestoresTheScopeAndDropsTheFilter"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/NavigationStateTests.swift#testOpeningAServerInADeepSearchPaneHoldsTheScopeAtFolder"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/NavigationStateTests.swift#testLocalPaneKeepsAnyScopeItIsGiven"
        status: pass
    human_judgment: false
  - id: D3
    description: "The command palette omits Calculate All Folder Sizes and New File in a server pane and keeps them locally"
    requirement: SFTP-02
    verification:
      - kind: unit
        ref: "Tests/SharkTests/CommandPaletteAndKeyboardTests.swift#testPaletteHidesLocalOnlyActionsInARemotePane"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/CommandPaletteAndKeyboardTests.swift#testPaletteOffersLocalOnlyActionsInALocalPane"
        status: pass
    human_judgment: false
  - id: D4
    description: "Right-click menus, the menu bar and the Inspector layout on a real server: only Open, Open in New Tab, Quick Look, Cut/Copy/Paste, Rename, Copy Path, Open in Terminal and New Folder appear; the scope menu offers only This Folder; the Inspector shows name, kind, size, modified and permissions"
    requirement: SFTP-02
    verification: []
    human_judgment: true
    rationale: "SwiftUI menu and view branches have no unit seam and no server was reachable from this run; checked by build and by the 23-13 manual pass in the running app."

duration: 25min
completed: 2026-12-04
status: complete
commits: 3
plan_head_before: 3eae89f7fe3aa6e9a12b28f149a73da755c28861
plan_head_after: 9fefb3fb5f85d73bb5843ccbc0d177be14e26d00
---

# Phase 23 Plan 07: Remote-capable actions only Summary

A server pane now shows a read-only Inspector built from the listing, searches only the folder on screen, and hides every action that cannot work on a server from the item menu, empty-space menu, menu bar and command palette.

## Performance

- **Duration:** about 25 min
- **Tasks:** 3 of 3
- **Files:** 12 changed (291 insertions, 68 deletions), none new
- **Tests:** `swift test` runs 488 XCTest tests (4 skipped, 0 failures), up from 480 after 23-06. `swift build` and `swift build --disable-default-traits` are green.

## Accomplishments

- Tracer: `testInspectorMetadataFromListing` lists a 1234-byte `0640` file through a real `NavigationState` against the throwaway sshd and checks name, size, `0640`, `-rw-r-----`, a modified time within 2 minutes of the real one, and nil created and accessed dates.
- `FileMetadata(remote:)` does no file system access; the symbolic mode formatter is now one shared `MetadataExtractor.symbolicPermissions`. The Inspector draws the row's type icon, and hides tags, Get Info extras, the checksum and Created/Accessed for `sftp` targets.
- `searchScope` cannot leave `.folder` on a server pane, so a remote path is never a Spotlight root (T-23-22). `FinderSearchField(wideScopes:)` offers only This Folder and disables Name Only there.
- `contextMenu(for:)` dispatches to a new `remoteContextMenu` or the unchanged `localContextMenu`; the empty-space menu hides Show in Finder, tags, cloud items, file actions, Move to Trash and New File on a server.
- Menu bar: New File, Move to Trash, Share, AirDrop, Save Search as Smart Folder and Search This Mac are removed for a server pane. `findInCurrentFolder` ignores a wider scope there.
- `trashSelected()` returns at once for a server pane, which covers the menu bar, the Delete key path and `ContentView.trashSelectedItems` (T-23-21).

## Task Commits

1. **Task 1 (tracer): read-only inspector for remote items** - `5cad3c3` (feat)
2. **Task 2: folder-only search in remote panes** - `9c56956` (feat)
3. **Task 3: show only remote-capable actions** - `9fefb3f` (feat)

Tracer gate: the plan's `<verify>` is automated-only and the human verify mode is end-of-phase, so the integration test was run and passed before expanding.

## Decisions Made

See `key-decisions` above.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] `NavigationState.isRemote` already existed**
- **Found during:** Task 2
- **Issue:** the plan says to add `isRemote`; 23-05 had already added it (outside `#if`), so adding another would not compile.
- **Fix:** reused it; no new property.
- **Commit:** `9c56956`

**2. [Rule 2 - Missing critical] Leaving a server drops the typed filter**
- **Found during:** Task 2
- **Issue:** the plan only says to reset the scope to `.standard`. A filter typed on the server would then start a Spotlight search in the local folder the user went to.
- **Fix:** `pinSearchScope(leaving:)` clears `filterText` before restoring `.standard`; covered by `testLeavingTheServerWithBackRestoresTheScopeAndDropsTheFilter`.
- **Commit:** `9c56956`

**3. [Rule 3 - Blocking] Pin placed in `currentURL.didSet`, not in `navigateTo`**
- **Found during:** Task 2
- **Issue:** `navigateTo` calls `endSearch()` before `currentURL` changes, and `endSearch()` writes `.standard`, which the new guard reverts on the old (server) URL. Doing the transition in `navigateTo` would also miss Back, Forward and home resolution.
- **Fix:** the transition runs in `currentURL.didSet`, which every path goes through; the two initialisers set `.folder` directly because `didSet` does not run there.
- **Commit:** `9c56956`

**4. [Rule 3 - Blocking] ContentView.swift needed no Task 3 edit**
- **Found during:** Task 3
- **Issue:** the plan lists ContentView for the trash caller; `trashSelected()`'s own guard covers it.
- **Fix:** no change to that file in Task 3 (it changed in Task 2 for `wideScopes`).

### Process note

Task 2's behavior tests were run red first (5 failures) and then went green. Task 3 is marked `tdd="true"`, but the palette gating was written before its tests, so red-first was not followed there; the new tests do assert both sides (local keeps the entries, server drops them).

**Total deviations:** 4 (2 blocking, 1 missing critical, 1 no-op). **Impact:** no scope change.

## Authentication Gates

None.

## Known Stubs

None. Two behaviours still belong to later plans in this phase: Open on a remote file (it still hands the `sftp` URL to `NSWorkspace`, as before this plan) and Delete Permanently, so remote panes have no delete action and Cmd-Delete does nothing until 23-09.

## Owed at the end of the phase

Help (`MouseHelp.zones`), the website Features catalog, CHANGELOG, DESIGN.md and the What's New sheet are not changed here, as in 23-02, 23-05 and 23-06. New user-facing behaviour to cover then: read-only Inspector for server items, folder-only search on servers, and the trimmed server menus. No new strings were added, so there is no Localizable.strings change.

The pane was not driven in the running app: no server was reachable in this run and `scripts/run.sh` re-signs and relaunches Shark, which can raise privacy prompts. The menu, scope-picker and Inspector layouts are checked by build only (coverage D4).

## Threat Flags

None. T-23-21 holds because every trash entry point goes through `trashSelected()`, which returns for server panes, and the server menus no longer offer Move to Trash. T-23-22 holds because `searchScope` is held at `.folder` on server panes.

## Self-Check: PASSED

- Commits `5cad3c3`, `9c56956` and `9fefb3f` are ancestors of HEAD.
- `FileMetadata(remote:)` is in `FileMetadata.swift`, `wideScopes` in `FinderChromeView.swift` and `ContentView.swift`, `remoteContextMenu` in `DirectoryView.swift`, `isRemote` in `SharkApp.swift` and `CommandPaletteService.swift`.
- Full suite 488 tests, 0 failures; `swift build --disable-default-traits` green.
