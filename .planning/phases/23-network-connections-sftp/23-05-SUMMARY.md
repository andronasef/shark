---
phase: 23-network-connections-sftp
plan: 05
subsystem: navigation
tags: [sftp, navigation, path-bar, breadcrumb, symlink, titles, remote-path-entry]

requires:
  - phase: 23-01
    provides: SFTPLocation, SFTPService (list, pwd, cd) and the ThrowawaySSHD fixture
  - phase: 23-04
    provides: SFTPConnections state, RemoteFailure, NavigationState.isRemote and remoteFailure
provides:
  - "SFTPLocation.parent, appending, ancestors, displayPath and title"
  - "RemotePathInput.resolve: pure resolver for the Cmd+L text of a remote pane"
  - "NavigationState.editablePathText, canonical sftp URLs, openRemoteSymlink, commitRemotePathInput, remoteTitle"
  - "A server-rooted path bar and a remote subfolder chevron menu"
  - "folder - host titles for tabs, the toolbar and the pane header"
affects: [23-06, 23-07, 23-11, 23-13]

actuals:
  tokens: 21000
  tasks: 3
  commits: 3

tech-stack:
  added: []
  patterns:
    - "Locations are compared as SFTPLocation, never as raw URLs: Swift does not canonicalize sftp URLs, so Back, Forward and Up compare SFTPLocation(url:).url"
    - "The Cmd+L resolver is pure (home is passed in), so it is unit tested with no network; only the lookup of the server's home is async"
    - "Control characters are refused on the raw input, before trimming, so a trailing newline is rejected rather than dropped"

key-files:
  created: []
  modified:
    - Sources/Shark/Services/SFTP/SFTPLocation.swift
    - Sources/Shark/Services/SFTP/SFTPConnections.swift
    - Sources/Shark/State/NavigationState.swift
    - Sources/Shark/State/WorkspaceTab.swift
    - Sources/Shark/Models/FileItem.swift
    - Sources/Shark/Views/ContentView.swift
    - Sources/Shark/Views/Directory/DirectoryView.swift
    - Sources/Shark/Views/Workspace/DualPaneContainerView.swift
    - Sources/Shark/Views/Navigation/BreadcrumbBarView.swift
    - Sources/Shark/Views/Navigation/BottomPathBarView.swift
    - Sources/Shark/Services/URL+AncestorChain.swift
    - Sources/Shark/Services/SubfolderMenuBuilder.swift
    - Tests/SharkTests/SFTPIntegrationTests.swift
    - Tests/SharkTests/AncestorChainTests.swift
    - Tests/SharkTests/NavigationStateTests.swift
    - Sources/Shark/Resources/{en,de,es,fr,pt-BR,ja,zh-Hans,ar}.lproj/Localizable.strings

key-decisions:
  - "Back, Forward and Up compare the canonical SFTPLocation(url:).url, because Swift URL equality treats sftp://h and sftp://h/ differently."
  - "Whether a symlink leads to a folder is asked of the server when it is opened (pwd before and after a best-effort cd), since sftp has no stat. A link to a file opens like a file."
  - "Cmd+L text for a remote pane is user@host[:port]:/path, with :port only when not 22; the home folder shows as ~."
  - "Text that looks like an address (user@host:/path) whose host fails SFTPAddress validation is refused, never reinterpreted as a relative path. This closes the option-like host case (-oProxyCommand=...) for T-23-17."
  - "The title reads folder - host, just the host at the server root or home, and the host plus an ellipsis while the first connect is under way and nothing is listed."
  - "L10n.format is used for the title, not L10n.literal, because literal wraps in bidi isolation marks that must not sit in a tab title."

patterns-established:
  - "One editablePathText per pane: displayPath for remote, the path for local. Every path-bar and Cmd+L assignment goes through it"

requirements-completed: [SFTP-02]

coverage:
  - id: D1
    description: "Opening a remote folder or a symlink that points at a folder on the server navigates into it, and Up returns to a location that compares equal to where the user was"
    requirement: SFTP-02
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testSymlinkedFolderOpensAndUpReturns"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testOpenServerListsHome"
        status: pass
    human_judgment: false
  - id: D2
    description: "The path bar chain is the server then the remote path, with spaces in names intact, and root and home have no parent"
    requirement: SFTP-02
    verification:
      - kind: unit
        ref: "Tests/SharkTests/AncestorChainTests.swift"
        status: pass
    human_judgment: false
  - id: D3
    description: "The chevron menu lists the subfolders of a remote folder, and only folders"
    requirement: SFTP-02
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testSubfolderMenuListsRemoteFolders"
        status: pass
    human_judgment: false
  - id: D4
    description: "Cmd+L accepts absolute, relative and ~ paths, ../ and ./ segments, user@host:/path and sftp:// addresses; committing navigates; bad input leaves the folder and shows Path not found"
    requirement: SFTP-02
    verification:
      - kind: unit
        ref: "Tests/SharkTests/NavigationStateTests.swift"
        status: pass
    human_judgment: false
  - id: D5
    description: "Control characters and option-like hosts in Cmd+L input are refused before anything reaches sftp (T-23-17)"
    requirement: SFTP-02
    verification:
      - kind: unit
        ref: "Tests/SharkTests/NavigationStateTests.swift#testRemoteInputRejectsControlCharactersAndOptionLikeHosts"
        status: pass
    human_judgment: false
  - id: D6
    description: "Tab, toolbar and pane header read folder - host, the host alone at the root or home, and the host with an ellipsis while connecting"
    requirement: SFTP-02
    verification:
      - kind: unit
        ref: "Tests/SharkTests/NavigationStateTests.swift"
        status: pass
    human_judgment: false
  - id: D7
    description: "How the server segment, the chevron menu, the Cmd+L field and the titles look in the running app, in light and dark mode and right to left"
    requirement: SFTP-02
    verification:
      - kind: manual
        ref: "23-13 human check: remote navigation, path bar and titles"
        status: pending
    human_judgment: true

duration: 12min
completed: 2026-12-04
status: complete
commits: 3
plan_head_before: bd378abb31a7610952231409724dabd52f7740e0
plan_head_after: b6005fa3eb2e73ffbf4c6632c92356bb60f022d1
---

# Phase 23 Plan 05: Remote navigation Summary

Moving around inside a server now works like moving around a local disk: symlinked folders open on the server, Back, Forward and Up return to equal locations, the path bar is rooted at the server with a working subfolder menu, Cmd+L takes remote paths and addresses, and tabs read `folder - host`.

## Performance

- **Duration:** about 12 min between the first and last task commit
- **Tasks:** 3 of 3
- **Files:** 23 changed (511 insertions, 40 deletions), none new
- **Tests:** `swift test` runs 474 XCTest tests (4 skipped, 0 failures). The baseline before this plan was 457 XCTest tests after 23-04; the plan added the integration, path-chain and Cmd+L tests listed in the coverage block. `swift build --disable-default-traits` (the App Store build) is green.

## Accomplishments

- Tracer: a symlink that points at a folder on the throwaway sshd opens, and Up from there returns to an equal canonical URL.
- `SFTPLocation` gained `parent`, `appending`, `ancestors`, `displayPath` and `title`; root and home have no parent.
- The path bar's first segment is the server (`server.rack` plus the alias or host) and the rest are the remote path. Tooltips and Copy Path use `user@host:/path`.
- The chevron menu reads remote subfolders through `SFTPService.list`, folders only.
- `RemotePathInput.resolve` handles absolute, relative, `~`, `~/sub`, `.` and `..`, `user@host[:port]:/path` and `sftp://`. Another server's address opens that server in this pane.
- `NavigationState.remoteTitle` feeds `WorkspaceTab.name(of:)`, the toolbar location and the dual-pane header.

## Task Commits

1. **Task 1 (tracer): canonical remote URLs, symlinked folders, Back/Forward/Up** - `b6c3384` (feat)
2. **Task 2: server-rooted path bar and remote subfolder menu** - `96570a2` (feat)
3. **Task 3: Cmd+L remote path entry and folder - host titles** - `b6005fa` (feat)

Tracer gate: the plan's `<verify>` is automated-only and the human verify mode is end-of-phase, so the symlink and Up integration test was re-run after Task 1 and passed before expanding.

## Decisions Made

See `key-decisions` above.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Tests needed to set a connection state**
- **Found during:** Task 3
- **Issue:** the title while connecting could not be tested because `SFTPConnections.states` was `private(set)`.
- **Fix:** widened to an internal `var`.
- **Files modified:** `Sources/Shark/Services/SFTP/SFTPConnections.swift`
- **Commit:** `b6005fa`

**2. [Rule 2 - Missing critical] Cmd+L input hardening (T-23-17)**
- **Found during:** Task 3, by the new rejection test
- **Issue:** trimming ran before the control-character check, so `/etc\r` was accepted; and an address-shaped text with an option-like host (`-oProxyCommand=x@h:/p`) fell through to relative-path handling.
- **Fix:** control characters are refused on the raw input before trimming; an address shape with an invalid host now returns nil.
- **Files modified:** `Sources/Shark/Services/SFTP/SFTPLocation.swift`
- **Commit:** `b6005fa`

**3. [Rule 3 - Blocking] Pane header title**
- **Found during:** Task 3
- **Issue:** the dual-pane header showed the plain folder name, so a remote pane would have disagreed with its tab.
- **Fix:** `DualPaneContainerView` prefers `remoteTitle` (a file beyond the plan's `files_modified` list).
- **Files modified:** `Sources/Shark/Views/Workspace/DualPaneContainerView.swift`
- **Commit:** `b6005fa`

### Process note

Task 1 added the `SFTPLocation` helpers (`ancestors`, `displayPath`, `title`, `parent`) before the Task 2 and Task 3 tests were written, so those tests were written after the implementation rather than first. The tests still failed on the two real defects above, so they caught regressions, but the strict red-first order was not followed for them.

## Authentication Gates

None.

## Known Stubs

None.

## Owed at the end of the phase

Help (MouseHelp.zones), the website Features catalog, CHANGELOG, DESIGN.md and the What's New sheet are not changed here. As noted in 23-02, they are owed before the phase release tag. The new user-facing pieces to cover then: the server segment of the path bar, the remote subfolder menu, Cmd+L with remote addresses, and `folder - host` titles.

## Threat Flags

None. Cmd+L input reaches sftp only through `SFTPAddress` validation and `SFTPBatch.quote`; control characters are refused.

## Self-Check: PASSED

- Commits `b6c3384`, `96570a2`, `b6005fa` are ancestors of HEAD.
- `remoteTitle` is present in `WorkspaceTab.swift` and `ContentView.swift`; `sftp` is present in `NavigationStateTests.swift`.
- Full suite 474 tests, 0 failures; `swift build --disable-default-traits` green.
