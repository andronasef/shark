---
phase: 23-network-connections-sftp
plan: 09
subsystem: sftp-remote-edits
tags: [sftp, rename, new-folder, delete, confirmation, context-menu, localization]

requires:
  - phase: 23-07
    provides: remote-gated menus (Move to Trash hidden on server panes, New File hidden)
  - phase: 23-08
    provides: SFTPService.rename and SFTPService.remove (recursive, never follows links)
provides:
  - "commitRename remote branch: extension-change alert, name rules, fresh-listing clash check, no undo"
  - "SFTPService.makeDirectory and NavigationState.createRemoteFolder (same ' 1', ' 2' numbering as local)"
  - "RemoteDeleteConfirmation.text(for:) and NavigationState.deleteSelectedPermanently(confirm:)"
  - "Delete Permanently… in the item menu, the empty-space menu, the File menu (moveToTrash shortcut slot) and the toolbar trash"
affects: [23-10, 23-13, 23-14, 23-15]

actuals:
  tokens: 8800
  tasks: 3
  commits: 3

tech-stack:
  added: []
  patterns:
    - "Public wrappers stay ungated and bodies sit under #if Sparkle, so callers in views and menus compile in --disable-default-traits"
    - "A confirm closure is the test seam for a modal alert (deleteSelectedPermanently(confirm:))"
    - "Rename clash check is an exact name match against a fresh listing, because OpenSSH rename can overwrite via posix-rename"

key-files:
  created: []
  modified:
    - Sources/Shark/State/NavigationState.swift
    - Sources/Shark/Services/SFTP/SFTPService.swift
    - Sources/Shark/Views/Operations/NewItemSheet.swift
    - Sources/Shark/Views/Directory/DirectoryView.swift
    - Sources/Shark/Views/ContentView.swift
    - Sources/Shark/SharkApp.swift
    - Tests/SharkTests/SFTPIntegrationTests.swift
    - Tests/SharkTests/NavigationStateTests.swift
    - Sources/Shark/Resources/en.lproj/Localizable.strings
    - Sources/Shark/Resources/de.lproj/Localizable.strings
    - Sources/Shark/Resources/es.lproj/Localizable.strings
    - Sources/Shark/Resources/fr.lproj/Localizable.strings
    - Sources/Shark/Resources/pt-BR.lproj/Localizable.strings
    - Sources/Shark/Resources/ja.lproj/Localizable.strings
    - Sources/Shark/Resources/zh-Hans.lproj/Localizable.strings
    - Sources/Shark/Resources/ar.lproj/Localizable.strings

key-decisions:
  - "The rename clash check matches the exact new name, so a case-only rename works and only a really existing 'Foo' is refused; no separate case-only branch."
  - "NewItemSheet takes the pane's NavigationState (required init parameter) so a server pane creates its folder on the server; both sheet call sites (DirectoryView, ContentView) pass it."
  - "Delete Permanently… reuses the moveToTrash shortcut slot in the File menu, so a customised shortcut still applies and a server pane never has two delete commands."
  - "A context menu opened on an item outside the selection selects it before deleting, so the confirmation names exactly what is deleted."
  - "The plural key 'Delete %d items permanently?' is a plain format key in all 8 .strings files for now; 23-14 converts it to stringsdict."

patterns-established:
  - "Server edits (rename, new folder, delete) record no Undo entry"

requirements-completed: []

coverage:
  - id: D1
    description: "Inline rename on a server renames the file there, refuses a taken name without touching either file, and is not added to Undo"
    requirement: SFTP-03
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testRenameRemoteFile"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testRenameRefusesTakenName"
        status: pass
    human_judgment: false
  - id: D2
    description: "New Folder on a server creates the folder, numbers a repeat as 'new 1', refuses 'a/b', and is not added to Undo"
    requirement: SFTP-03
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testNewFolderOnServer"
        status: pass
    human_judgment: false
  - id: D3
    description: "Delete Permanently asks first (Cancel deletes nothing), removes a folder with a file, a subfolder and a link to an outside folder, never follows the link, and is not added to Undo"
    requirement: SFTP-03
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testDeletePermanentlyNeverFollowsLinks"
        status: pass
    human_judgment: false
  - id: D4
    description: "Alert wording for one file, one folder and several items matches UI-SPEC section 10"
    requirement: SFTP-03
    verification:
      - kind: unit
        ref: "Tests/SharkTests/NavigationStateTests.swift#testDeleteConfirmationForOneFile"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/NavigationStateTests.swift#testDeleteConfirmationForOneFolder"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/NavigationStateTests.swift#testDeleteConfirmationForSeveralItems"
        status: pass
    human_judgment: false
  - id: D5
    description: "The real NSAlert (warning style, Cancel first as default and Esc, red Delete), the Delete Permanently… menu items with their xmark.bin icon and the ⌘⌫ shortcut, and the New Folder sheet on a live server pane look and behave right"
    requirement: SFTP-03
    verification: []
    human_judgment: true
    rationale: "Alert layout, default-button behaviour and menu appearance are not asserted by any test; the confirm closure replaces the alert in tests."

duration: 8min
completed: 2026-12-04
status: complete
plan_head_before: 68a0d595464611ff5840139fef450a21c43f3a03
plan_head_after: fdb3260742b3290cbc81eaff5e48498e77b4c5b9
commits: 3
---

# Phase 23 Plan 09: Remote rename, New Folder and confirmed delete Summary

**Rename, New Folder and Delete Permanently… now work in server panes over sftp: rename refuses taken names via a fresh listing, New Folder numbers repeats like local, and delete always asks first (Cancel default), never follows symlinks, and none of the three touch Undo.**

## Performance

- **Duration:** about 8 min
- **Started:** 2026-12-04T09:49:00Z
- **Completed:** 2026-12-04T09:57:45Z
- **Tasks:** 3
- **Files modified:** 16

## Accomplishments
- `commitRename` has a remote branch: kind comes from the listed item, the same extension-change alert and name rules apply, and a taken name raises "already exists" before anything is renamed (OpenSSH would otherwise overwrite).
- New Folder works from the menu, toolbar, empty state and context menu on a server pane, through `NewItemSheet` calling `createRemoteFolder` (home folders are resolved first).
- Delete Permanently… replaces Move to Trash on server panes in the item menu, the empty-space menu, the File menu (⌘⌫ slot) and the toolbar trash, with the UI-SPEC section 10 wording and a confirm closure test seam.
- New strings added to all 8 `Localizable.strings` files.

## Task Commits

1. **Task 1: rename a file in a remote pane (tracer)** - `4e10f07` (feat)
2. **Task 2: New Folder on a server** - `277f402` (feat)
3. **Task 3: Delete Permanently… with confirmation** - `fdb3260` (feat)

**Plan metadata:** committed after this file (docs: complete plan)

## Files Created/Modified
- `Sources/Shark/State/NavigationState.swift` - remote rename, `createRemoteFolder`, `deleteSelectedPermanently`, `RemoteDeleteConfirmation`
- `Sources/Shark/Services/SFTP/SFTPService.swift` - `makeDirectory`
- `Sources/Shark/Views/Operations/NewItemSheet.swift` - server branch for folders, plain failure reasons
- `Sources/Shark/Views/Directory/DirectoryView.swift`, `ContentView.swift`, `SharkApp.swift` - Delete Permanently… entry points; sheet call sites pass the pane
- `Tests/SharkTests/SFTPIntegrationTests.swift`, `NavigationStateTests.swift` - 4 integration tests and 3 wording tests
- `Sources/Shark/Resources/*.lproj/Localizable.strings` - 8 new keys in each language

## Decisions Made
See `key-decisions` in the frontmatter. Notable: an exact-name clash check (no special case for case-only renames), and `deleteSelectedPermanently` is an ungated wrapper with a `#if Sparkle` body so the menus compile without the trait.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical] Remote failures shown as plain reasons in the New Folder sheet**
- **Found during:** Task 2
- **Issue:** `NewItemSheet` showed `error.localizedDescription`, which for a server failure would print raw ssh text.
- **Fix:** A `message(for:onServer:)` helper uses `RemoteFailure.transferReason` for non-file parents.
- **Files modified:** Sources/Shark/Views/Operations/NewItemSheet.swift
- **Committed in:** 277f402

**2. [Rule 1 - Bug] Home folder as the New Folder parent**
- **Found during:** Task 2
- **Issue:** A pane on the unresolved home location has an empty path, so `appending` would have built `/name`.
- **Fix:** `createRemoteFolder` resolves home with `homePath` before listing and creating.
- **Committed in:** 277f402

**3. [Rule 3 - Blocking] Delete wrapper compiled for the non-Sparkle build**
- **Found during:** Task 3
- **Issue:** The views and menu call `deleteSelectedPermanently` outside `#if Sparkle`, which would not compile under `--disable-default-traits`.
- **Fix:** Wrapper is ungated, body gated; `swift build --disable-default-traits` passes.
- **Committed in:** fdb3260

**4. [Rule 2 - Missing critical] Context-menu delete selects its targets first**
- **Found during:** Task 3
- **Issue:** The item menu can be opened on an item outside the selection, so the alert (which reads the selection) would name something else.
- **Fix:** The menu button sets the selection to its targets before asking.
- **Committed in:** fdb3260

---

**Total deviations:** 4 auto-fixed (1 bug, 2 missing critical, 1 blocking)
**Impact on plan:** All needed for correctness and for the destructive confirmation to name what it deletes. No scope creep.

## Issues Encountered
- The first run of the delete test compared the alert title against a name wrapped in `L10n.literal` isolation marks; the test now strips them.

## Known Stubs

None.

## Threat Flags

None. T-23-27 (names validated, paths through `SFTPBatch.quote`, fresh-listing clash check) and T-23-28 (confirmation with Cancel default, links `rm`'d and never walked, proven by the outside-folder test) are mitigated as planned.

## Verification
- `swift build`, `swift build --disable-default-traits`: pass
- `swift test`: 515 tests, 4 skipped, 0 failures
- `swift test --filter "SFTPIntegrationTests|NavigationStateTests"`: 54 tests, 0 failures

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness
- Remote rename, New Folder and delete are in place. `CHANGELOG.md`, the website features page and the plural stringsdict conversion for "Delete %d items permanently?" are left to the later plans in this phase (23-14, 23-15).
- SFTP-03 stays open in REQUIREMENTS.md; the orchestrator reconciles it at phase end.

## Self-Check: PASSED

- Files: NavigationState.swift, SFTPService.swift, NewItemSheet.swift, SFTPIntegrationTests.swift, NavigationStateTests.swift all exist.
- Commits: 4e10f07, 277f402, fdb3260 are ancestors of HEAD.

---
*Phase: 23-network-connections-sftp*
*Completed: 2026-12-04*
