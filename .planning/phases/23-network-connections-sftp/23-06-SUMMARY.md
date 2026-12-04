---
phase: 23-network-connections-sftp
plan: 06
subsystem: terminal
tags: [sftp, ssh, terminal, controlmaster, shell-quoting, previews, fsevents]

requires:
  - phase: 23-01
    provides: SFTPService (controlPath, extraOptions), SFTPLocation, ThrowawaySSHD fixture
  - phase: 23-04
    provides: SFTPConnections.ensureConnected and the sign-in sheets
  - phase: 23-05
    provides: canonical remote URLs, SFTPLocation.parent and displayPath, FileItem.isRemote
provides:
  - "SFTPService.terminalArguments(for:) and remoteShellCommand(for:): the ssh argv over the open master"
  - "WorkspaceState.openRemoteTerminal(at:isFolder:from:) and EmbeddedTerminalRequest.sshArguments/remoteLabel"
  - "PTYSession.prepareRemoteSession(arguments:label:), sshCommandLine, remoteLabel; useDirectory handles sftp URLs"
  - "Remote panes run no FSEvents watcher or free-space read; remote files never hover-preview"
  - "Gallery and Miller preview show Press Space to preview for remote files"
affects: [23-07, 23-11, 23-13]

actuals:
  tokens: 6000
  tasks: 2
  commits: 2

tech-stack:
  added: []
  patterns:
    - "The remote path is untrusted and goes through the single tested String.shellQuoted; $SHELL is left unquoted so the remote shell expands it"
    - "ssh argv is an array run through /usr/bin/ssh by the PTY, never through a local shell"
    - "One guard at a shared entry (HoverPreviewService.supportsPreview isFileURL) covers every hover caller"

key-files:
  created: []
  modified:
    - Sources/Shark/Services/SFTP/SFTPService.swift
    - Sources/Shark/State/WorkspaceState.swift
    - Sources/Shark/Terminal/PTYSession.swift
    - Sources/Shark/Terminal/TerminalMenuItems.swift
    - Sources/Shark/Terminal/TerminalDrawerContainerView.swift
    - Sources/Shark/Views/ContentView.swift
    - Sources/Shark/Views/Directory/DirectoryView.swift
    - Sources/Shark/Views/Directory/MillerColumnsView.swift
    - Sources/Shark/Views/Workspace/TabItemView.swift
    - Sources/Shark/Services/HoverPreviewService.swift
    - Tests/SharkTests/SFTPIntegrationTests.swift
    - Tests/SharkTests/TerminalOpeningTests.swift
    - Tests/SharkTests/HoverPreviewTests.swift
    - Sources/Shark/Resources/{en,de,es,fr,pt-BR,ja,zh-Hans,ar}.lproj/Localizable.strings

key-decisions:
  - "Open in Terminal connects through SFTPConnections.ensureConnected, not SFTPService directly, so the sidebar state and the 23-03 sign-in sheets stay correct and no prompt ever reaches the terminal."
  - "The remote command is cd <quoted path>; exec $SHELL -l with no BatchMode, so a dead master falls back to an ordinary login in the terminal."
  - "The drawer toggled open on a remote pane starts a local shell in the home folder; Open in Terminal is how to get a server shell (reversible, one branch in ContentView.prepareTerminal)."
  - "A cancelled sign-in from Open in Terminal shows no alert."
  - "Press Space to preview shows for remote files only, not folders."

patterns-established:
  - "TerminalMenuItems takes isFolder so a remote file opens its parent folder without a server round trip"

requirements-completed: [SFTP-02]

coverage:
  - id: D1
    description: "Open in Terminal on a server folder runs a shell in exactly that folder over the existing master, including a folder named with quotes, spaces and a dollar sign"
    requirement: SFTP-02
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testTerminalArgumentsOpenShellInFolder"
        status: pass
    human_judgment: false
  - id: D2
    description: "A hostile server path (quote, space, dollar, semicolon) is one literal word in the remote command; home has no cd; every ssh argument is quoted in the copied command"
    requirement: SFTP-02
    verification:
      - kind: unit
        ref: "Tests/SharkTests/TerminalOpeningTests.swift#testRemoteShellCommandQuotesHostilePaths"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/TerminalOpeningTests.swift#testRemoteShellCommandForHomeHasNoCd"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/TerminalOpeningTests.swift#testSSHCommandLineQuotesEveryArgument"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/TerminalOpeningTests.swift#testUseDirectoryOnSFTPURLNeedsNoLocalFile"
        status: pass
    human_judgment: false
  - id: D3
    description: "Remote files never hover-preview, while local files still do"
    requirement: SFTP-02
    verification:
      - kind: unit
        ref: "Tests/SharkTests/HoverPreviewTests.swift#testServerFilesNeverPreview"
        status: pass
    human_judgment: false
  - id: D4
    description: "Remote panes stop the FSEvents watcher and skip the free-space read; gallery and Miller show Press Space to preview; Miller hides Created and shows the server folder; a pinned remote tab uses the folder icon"
    requirement: SFTP-02
    verification: []
    human_judgment: true
    rationale: "SwiftUI view branches with no unit seam; checked by build and by the 23-13 manual pass in the running app."
  - id: D5
    description: "The embedded terminal in the running app: Open in Terminal on a server folder starts in that folder, the Started in label reads user@host:/path, and Copy ssh Command appears when a terminal is already running"
    requirement: SFTP-02
    verification: []
    human_judgment: true
    rationale: "PTY and drawer behaviour is not driven by the test suite; the argv it runs is covered by D1."

duration: 15min
completed: 2026-12-04
status: complete
commits: 2
plan_head_before: d7b61cc9ddaa3356040a606733f5daf8062990e7
plan_head_after: ada1f82dcb141d5766517e3dd713506166aefc9e
---

# Phase 23 Plan 06: Remote terminal and local-only gating Summary

Open in Terminal on a server folder now starts an embedded ssh session in that folder over the already-open ControlMaster, with the path quoted for the remote shell, and remote panes no longer run FSEvents, free-space reads, thumbnails or hover previews.

## Performance

- **Duration:** about 15 min
- **Tasks:** 2 of 2
- **Files:** 21 changed (228 insertions, 13 deletions), none new
- **Tests:** `swift test` runs 480 XCTest tests (4 skipped, 0 failures), up from 474 after 23-05. `swift build` and `swift build --disable-default-traits` are green.

## Accomplishments

- Tracer: `testTerminalArgumentsOpenShellInFolder` runs the real `ssh` argv against the throwaway sshd, in a folder named `term dir 'q' $x`, and the login shell prints that exact path.
- `SFTPService.remoteShellCommand` and `terminalArguments` build `ssh -t -o ControlPath=... -o ControlMaster=no [-p N] -- user@host 'cd <quoted>; exec $SHELL -l'`.
- `WorkspaceState.openRemoteTerminal` connects first (askpass sheets, never the terminal), picks the owning pane, and sets the request; `PTYSession` runs `/usr/bin/ssh` with those arguments, and `restart()` keeps them.
- The context menu shows a single Open in Terminal for sftp URLs. When a terminal is already running, the alert offers Copy ssh Command.
- `HoverPreviewService.supportsPreview` returns false for non-file URLs, which covers rows, grid and path bar.
- The folder task stops the watcher and clears free space for remote panes. Gallery and Miller show Press Space to preview; Miller hides Created and shows the parent folder on the server; a pinned remote tab uses the generic folder icon.

## Task Commits

1. **Task 1 (tracer): open remote folders in the terminal** - `953dd80` (feat)
2. **Task 2: keep local-only previews and watchers out of remote panes** - `ada1f82` (feat)

Tracer gate: the plan's `<verify>` is automated-only and the human verify mode is end-of-phase, so the terminal integration test was run and passed before expanding.

## Decisions Made

See `key-decisions` above.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Connect through SFTPConnections, not SFTPService**
- **Found during:** Task 1
- **Issue:** the plan says to await `SFTPService.shared.ensureConnected`; 23-04 put the state machine and sign-in handling in `SFTPConnections.ensureConnected`, which wraps it. Calling the actor directly would leave the sidebar state stale.
- **Fix:** `openRemoteTerminal` awaits `SFTPConnections.shared.ensureConnected`.
- **Commit:** `953dd80`

**2. [Rule 3 - Blocking] Files beyond files_modified**
- **Found during:** Task 1
- **Issue:** a remote file must open its parent, which needs the item's folder flag at the menu call site; and the new strings go in all 8 locales.
- **Fix:** `TerminalMenuItems` gained `isFolder`, passed from `DirectoryView`; strings added to all 8 `Localizable.strings` (Copy ssh Command, its alert text, Press Space to preview).
- **Commit:** `953dd80`, `ada1f82`

**3. [Rule 2 - Missing critical] Cancelled sign-in is not an error**
- **Found during:** Task 1
- **Issue:** cancelling the sheet from Open in Terminal would have shown an error alert.
- **Fix:** `SFTPError.cancelledByUser` is swallowed in the menu action.
- **Commit:** `953dd80`

**4. [Rule 3 - Blocking] sshCommandLine is nonisolated**
- **Found during:** Task 1
- **Issue:** a pure static on a MainActor class could not be called from a synchronous test.
- **Fix:** `nonisolated static func sshCommandLine`.
- **Commit:** `953dd80`

### Process note

The plan marks Task 2 `tdd="true"`, but the `supportsPreview` guard was written before its test, so red-first was not followed there. The new test does exercise the guard and passes for sftp URLs while local URLs still preview.

**Total deviations:** 4 auto-fixed (3 blocking, 1 missing critical). **Impact:** no scope change.

## Authentication Gates

None.

## Known Stubs

None. Press Space to preview names a gesture whose remote handler (download on demand, 50 MB cap) belongs to a later plan in this phase; until it lands, Space on a remote file does not preview.

## Owed at the end of the phase

Help (MouseHelp.zones), the website Features catalog, CHANGELOG, DESIGN.md and the What's New sheet are not changed here, as in 23-02 and 23-05. New user-facing pieces to cover then: Open in Terminal on server folders, Copy ssh Command, and the remote preview placeholder.

## Threat Flags

None. T-23-19 (shell path) is covered by the quote unit test and the integration test; T-23-20 holds because the destination follows `--`, host and user come from a validated `SFTPLocation`, and the argv never passes through a local shell.

## Self-Check: PASSED

- Commits `953dd80` and `ada1f82` are ancestors of HEAD.
- `terminalArguments` is in `SFTPService.swift`, `prepareRemoteSession` in `PTYSession.swift`, `Press Space to preview` in both `DirectoryView.swift` and `MillerColumnsView.swift`.
- Full suite 480 tests, 0 failures; `swift build --disable-default-traits` green.
