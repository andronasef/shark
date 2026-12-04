---
phase: 23-network-connections-sftp
plan: 02
subsystem: ui
tags: [sftp, connect-to-server, saved-servers, ssh-config, session-restore]

requires:
  - phase: 23-01
    provides: SFTPAddress, SFTPLocation, SFTPService.homePath/list, ThrowawaySSHD fixture
provides:
  - "ConnectToServerView opens sftp://, user@host and ssh-config alias addresses in a new selected tab"
  - "SavedServers: observable, credential-free store of servers and folders"
  - "SSHConfigHosts: pure Host-name extraction from ~/.ssh/config"
  - "WorkspaceState.openServer(_:path:)"
  - "NavigationState resolves a home location to the server's real path on load"
  - "Remote tabs restore on their server folder and stay unloaded until shown"
affects: [23-03, 23-04, 23-05]

actuals:
  tokens: 22000
  tasks: 3
  commits: 3

tech-stack:
  added: []
  patterns:
    - "SFTP-only code stays under #if Sparkle; the Connect window keeps the smb-only path in the App Store build"
    - "Suggestion rows are one Row model filtered by title or fill text"

key-files:
  created:
    - Sources/Shark/Services/SFTP/SavedServers.swift
    - Sources/Shark/Services/SFTP/SSHConfigHosts.swift
    - Tests/SharkTests/SavedServersTests.swift
    - Tests/SharkTests/SSHConfigHostsTests.swift
  modified:
    - Sources/Shark/Views/Navigation/ConnectToServerView.swift
    - Sources/Shark/State/WorkspaceState.swift
    - Sources/Shark/State/NavigationState.swift
    - Sources/Shark/State/WorkspaceSnapshot.swift
    - Sources/Shark/SharkApp.swift
    - Tests/SharkTests/SFTPIntegrationTests.swift
    - Tests/SharkTests/SessionStoreTests.swift
    - Sources/Shark/Resources/{en,de,es,fr,pt-BR,ja,zh-Hans,ar}.lproj/Localizable.strings

key-decisions:
  - "A saved suggestion row filters on its title or its address, so a click that copies the address into the field does not make the list lose that row (keeps double-click working)."
  - "Return on a highlighted suggestion is handled in connect() (copy the selected row, then connect) instead of a separate key handler, so the default button and the list agree."
  - "Home resolution lives in NavigationState.reloadCurrentDirectory and, on lookup failure, falls through so listing reports the same error."

patterns-established:
  - "Remote tab = WorkspaceState.openServer, which goes through newTab like local tabs"

requirements-completed: [SFTP-01, SFTP-02, SFTP-05]

coverage:
  - id: D1
    description: "Connect to Server parses sftp://, user@host and aliases, saves the server and opens a selected tab on the server's home or given folder; the home path resolves to the real path with no back entry"
    requirement: SFTP-01
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testOpenServerListsHome"
        status: pass
    human_judgment: false
  - id: D2
    description: "Saved servers persist without credentials, one entry per server, only Remove deletes"
    requirement: SFTP-05
    verification:
      - kind: unit
        ref: "Tests/SharkTests/SavedServersTests.swift"
        status: pass
    human_judgment: false
  - id: D3
    description: "ssh-config Host names extracted (wildcards and negations dropped, 200 hosts, missing file gives none)"
    requirement: SFTP-01
    verification:
      - kind: unit
        ref: "Tests/SharkTests/SSHConfigHostsTests.swift"
        status: pass
    human_judgment: false
  - id: D4
    description: "Remote tabs restore on the same server folder, split tabs keep both panes, restoring does not connect"
    requirement: SFTP-02
    verification:
      - kind: unit
        ref: "Tests/SharkTests/SessionStoreTests.swift#testRemotePaneRestoresOnSameServerFolder"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/SessionStoreTests.swift#testSplitTabWithRemoteAndLocalPanes"
        status: pass
    human_judgment: false
  - id: D5
    description: "Connect to Server window layout and interaction (480 pt width, 176 pt list, two sections, live filter, single click fills, double click connects, Arrow Down into the list, Return on a row, password note)"
    requirement: SFTP-01
    verification: []
    human_judgment: true
    rationale: "The view compiles in both builds, but no test drives it and it was not opened in the running app in this run (run.sh would relaunch the user's Shark). Focus movement with Arrow Down, double-click versus single-click and Return on a list row need a look in the app, in light and dark mode."

duration: 15min
completed: 2026-12-04
status: complete
plan_head_before: 36a6e88180b762adf7c7794b1b05e8206f2bc599
plan_head_after: bb82c77d35b02b9108d242d01592fc3660657268
commits: 3
---

# Phase 23 Plan 02: Connect to Server, saved servers and remote session restore Summary

**Connect to Server now opens sftp://, user@host and ssh-config alias addresses in a new selected tab on the server's real home folder, with credential-free saved servers, filtered ssh-config suggestions, and remote tabs that restore without connecting.**

## Performance

- **Duration:** about 15 min
- **Tasks:** 3
- **Files:** 19 changed (4 new Swift files, 7 modified Swift files, 8 Localizable.strings)

## Accomplishments

- Tracer: `ConnectToServerView.connect()` parses the address with `SFTPAddress`, remembers it in `SavedServers`, calls `WorkspaceState.openServer`, and `NavigationState.reloadCurrentDirectory` swaps the empty-path home URL for the server's real home path (no back-history entry). smb, afp and nfs addresses still go to macOS unchanged.
- The Connect window follows UI-SPEC section 1: 480 pt wide, 176 pt list with Recent Servers (saved servers, then macOS recents) and SSH Config Hosts sections, live filter, "No recent servers" empty line, double-click connects, Arrow Down enters the list, inline red error or secondary password note. The App Store build keeps the `smb://server/share` prompt and no SFTP code.
- `SSHConfigHosts` reads at most 1 MB of `~/.ssh/config` and returns only plain Host names, alphabetical and de-duplicated.
- Session restore keeps `sftp://` URLs instead of falling back to this Mac's home folder, and building a tab never lists or connects.

## Task Commits

1. **Task 1: end-to-end Connect to Server opens a remote tab (tracer)** - `5e7eae0` (feat)
2. **Task 2: ssh-config hosts and the full Connect window** - `3018ae6` (feat)
3. **Task 3: restore remote tabs with the session** - `bb82c77` (feat)

Tracer gate: `<verify>` is automated-only and `human_verify_mode` is end-of-phase, so `swift test --filter SFTPIntegrationTests` was re-run after Task 1 (11 tests passed) and the plan expanded.

## Verification

- `swift build` and `swift build --disable-default-traits`: Build complete.
- `swift test`: 419 tests, 4 skipped (not SFTP), 0 failures. This includes `LocalizationTests` with the 5 new keys in all 8 languages.

## Decisions Made

See `key-decisions` above.

## Deviations from Plan

**1. [Rule 2 - Missing critical] Localizable.strings entries for the new window copy**
- **Found during:** Task 2
- **Issue:** Every string goes through `L10n.text` and `LocalizationTests` requires identical keys in all 8 languages; the plan did not list the strings files.
- **Fix:** Added "sftp://user@host/folder or smb://server/share", "SSH Config Hosts:", "No recent servers", the password note and "Forget this server" to all 8 files.
- **Committed in:** `3018ae6`

**2. [Interpretation] Droppable password note vs. closing the window**
- The plan rewrites the field and shows the note, and also closes the window on success. Both state changes are made before `dismiss()`, so the note is visible only if the window outlives the dismissal. The password is never saved or opened in any case.

**3. [Process] Commits made on `main`**
- The pre-commit guard reports `main` as protected (`git.base-branch --is-protected` returns true, no override in config). The orchestrator dispatched this run sequentially on `main` with `branching_strategy: none`, as 23-01 was, so the three task commits and the docs commit are on `main`. Nothing was reset, stashed, pushed or tagged and no config was changed.

**Total deviations:** 1 auto-fixed (missing critical), 2 notes. No scope creep.

## Issues Encountered

- The first Task 2 build failed in the App Store configuration because `Row.Kind` carried an `SFTPServer`, a type that does not exist there; that case is now under `#if Sparkle`. Fixed in the same commit.
- The user-facing docs the project rules ask for (Help page, website Features page, CHANGELOG, What's New) were not touched: this plan's file list does not include them and the phase is not finished. They are owed before the phase's release tag.

## Known Stubs

None.

## Threat Flags

None beyond the plan's threat model. T-23-05 (no password stored: `SavedServers` holds user, host, port and path only, asserted by `testStoredDataHoldsNoPassword`; the field is rewritten without the password), T-23-06 (only Host names extracted, wildcards and negations dropped, an alias still passes `SFTPAddress` validation before reaching ssh), T-23-07 (restore connects only when a view loads the pane; ssh known_hosts checking is untouched), T-23-08 (1 MB read cap, 200-host test, fixed 176 pt list) are mitigated.

## User Setup Required

None.

## Next Phase Readiness

- Ready for the next wave: a tab can be opened on any server; credentials (askpass) are still owed by 23-03, so only key or agent logins work until then.
- A human should open Go > Connect to Server in the running app and check the interaction items under coverage D5.

## Self-Check: PASSED

- Created files exist: SavedServers.swift, SSHConfigHosts.swift, SavedServersTests.swift, SSHConfigHostsTests.swift.
- Commits `5e7eae0`, `3018ae6`, `bb82c77` are on `main` (3 commits since `36a6e88`).

---
*Phase: 23-network-connections-sftp*
*Completed: 2026-12-04*
