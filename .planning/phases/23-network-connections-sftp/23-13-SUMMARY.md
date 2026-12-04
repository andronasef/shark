---
phase: 23-network-connections-sftp
plan: 13
subsystem: sftp-sidebar
tags: [sftp, sidebar, servers, disconnect, keychain, go-menu]

requires:
  - phase: 23-12
    provides: SFTPTransfers job control and cancel path with partial-file cleanup, RemoteStatePresentation
provides:
  - "ServersSidebarSection: flat Servers section between Locations/Folders and Tags, shown only when a server is saved"
  - "ServerRowLabel: pure label, selection, trailing-slot and dimming rules, plus forget(_:) (Remove from Servers)"
  - "SFTPConnections.disconnect(_:confirm:) that asks only while transfers run, then cancels them before closing the connection"
  - "SFTPTransfers.hasRunning(on:), cancelAll(on:), key(for:)"
  - "MenuCommand.disconnectFromServer (Go menu, no default shortcut, rebindable)"
affects: [23-14, 23-15]

actuals:
  tokens: 40000
  tasks: 3
  commits: 3

tech-stack:
  added: []
  patterns:
    - "The eject button sits beside the activate button in an HStack, never inside its label, so there are no nested buttons"
    - "Transfers carry a serverKey; disconnect awaits cancelAll(on:) so partial files are removed over the live connection before it closes"

key-files:
  created:
    - Sources/Shark/Views/Sidebar/ServersSidebarSection.swift
    - Tests/SharkTests/ServersSidebarTests.swift
  modified:
    - Sources/Shark/Views/Sidebar/PlacesSidebarView.swift
    - Sources/Shark/Services/SFTP/SFTPConnections.swift
    - Sources/Shark/Services/SFTP/SFTPTransfers.swift
    - Sources/Shark/Services/SFTP/RemoteEditCache.swift
    - Sources/Shark/Views/Directory/TransferStatusView.swift
    - Sources/Shark/Views/Navigation/ConnectToServerView.swift
    - Sources/Shark/Services/ShortcutStore.swift
    - Sources/Shark/SharkApp.swift
    - Sources/Shark/Views/Help/HelpView.swift
    - Tests/SharkTests/SFTPIntegrationTests.swift
    - Tests/SharkTests/ShortcutStoreTests.swift
    - Sources/Shark/Resources/*.lproj/Localizable.strings (all 8)

key-decisions:
  - "Disconnect asks only while a transfer to that server is running or queued; Cancel is the default button and Disconnect is destructive. Without transfers it disconnects at once."
  - "cancelAll(on:) is awaited before the connection closes, because partial-file cleanup needs the live connection."
  - "Remove from Servers has no confirmation and always deletes the Keychain secrets (password and key passphrases) with the entry; nothing on the server or disk is touched."
  - "The Disconnect from Server command and its Help bindings are inside #if Sparkle, so the App Store build is unchanged."
  - "A failed row shows the short failure title from RemoteStatePresentation as help text on the warning triangle."

requirements-completed: [SFTP-05]

coverage:
  - id: S1
    description: "Row labels use the alias or host, and user@host for every server whose host another saved server shares; selection is exact (the saved folder), the inside dot is anywhere on the server"
    requirement: SFTP-05
    verification:
      - kind: unit
        ref: "Tests/SharkTests/ServersSidebarTests.swift#testLabelsAddTheUserOnlyWhenAHostIsShared"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/ServersSidebarTests.swift#testSelectionIsExactAndInsideIsAnywhereOnTheServer"
        status: pass
    human_judgment: false
  - id: S2
    description: "The trailing slot is empty, spinner, eject or a warning with the short reason for disconnected, connecting, connected and failed; only a disconnected row is dimmed"
    requirement: SFTP-05
    verification:
      - kind: unit
        ref: "Tests/SharkTests/ServersSidebarTests.swift#testTheTrailingSlotFollowsTheConnectionState"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/ServersSidebarTests.swift#testOnlyADisconnectedRowIsDimmed"
        status: pass
    human_judgment: false
  - id: S3
    description: "T-23-36: Remove from Servers forgets the entry and deletes its Keychain secrets"
    requirement: SFTP-05
    verification:
      - kind: unit
        ref: "Tests/SharkTests/ServersSidebarTests.swift#testRemoveServerDeletesSecrets"
        status: pass
    human_judgment: false
  - id: S4
    description: "T-23-37: Disconnect during a transfer cancels it through the 23-08 cancel path and no partial file remains on the server; a disconnected pane stays until reconnect"
    requirement: SFTP-05
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testDisconnectCancelsTransfers"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testDisconnectedPaneStaysUntilReconnect"
        status: pass
    human_judgment: false
  - id: S5
    description: "Go > Disconnect from Server is a rebindable command in the Go menu with no default shortcut"
    requirement: SFTP-05
    verification:
      - kind: unit
        ref: "Tests/SharkTests/ShortcutStoreTests.swift#disconnectFromServerIsAnEditableGoCommandWithoutAKey"
        status: pass
    human_judgment: false
  - id: S6
    description: "New strings exist in all 8 languages with matching keys and format tokens"
    requirement: SFTP-05
    verification:
      - kind: unit
        ref: "Tests/SharkTests/LocalizationTests.swift"
        status: pass
    human_judgment: false
  - id: S7
    description: "In the running app: the Servers section looks right in both sidebar styles (spacing, hover, focus ring, eject hover), a row click connects and opens, the disconnect alert shows with Cancel as default, the failed triangle and spinner states render, and Go > Disconnect from Server enables only on a connected server pane"
    requirement: SFTP-05
    verification: []
    human_judgment: true
    rationale: "These are real SwiftUI/AppKit visuals, a real NSAlert and a live connection. Remote Login stays off here and the in-app pass is not scripted. The logic behind each is tested above against the throwaway sshd."

duration: 40min
completed: 2026-12-04
status: complete
commits: 3
plan_head_before: 6b87ac189a854f7618983f34965bd50ef05ac357
plan_head_after: bfa4876fc47f6934d694574e13e437b5013dba9b
---

# Phase 23 Plan 13: Servers sidebar section and disconnect Summary

A flat Servers section in the sidebar with live connection state per row, eject and Disconnect that cancel running transfers (asking first), Remove from Servers that also forgets the saved secrets, and a Go > Disconnect from Server command with no default shortcut.

## Performance

- **Duration:** about 40 min
- **Tasks:** 3 of 3 (Task 1 tracer, Tasks 2 and 3 tdd)
- **Files:** 21 changed (568 insertions, 5 deletions), 2 new
- **Tests:** `swift test` runs 545 XCTest tests (4 skipped, 0 failures) and 76 swift-testing tests, up from 539 and 75 after 23-12. `swift build` and `swift build --disable-default-traits` are green. LocalizationTests pass.

## Accomplishments

- Tracer: the Servers section appears between Locations/Folders and Tags only when a server is saved, in both sidebar styles. A click opens the server in the active pane (the pane connects through its own reload); middle-click or Command-click opens a new tab; rows join the keyboard focus order and take Space, Return and Left arrow.
- Row states: dimmed icon and label when disconnected, spinner while connecting, eject button when connected, orange warning with the short reason when failed, all in one fixed 20 pt trailing slot so labels truncate at the same place.
- Disconnect: eject or the context menu item cancels a connect in progress, or closes a live connection. While transfers to that server run it asks first (Cancel default); it cancels them, waits for partial files to be removed, then closes the connection.
- Remove from Servers: forgets the entry and calls `KeychainStore.deleteAll(for:)`; no confirmation, nothing on the server or disk is touched.
- Go > Disconnect from Server (`MenuCommand.disconnectFromServer`, no default shortcut), editable in Settings > Shortcuts; Help lists the four server sidebar bindings.

## Task Commits

1. **Task 1 (tracer): servers section in the sidebar** - `e172b7e` (feat)
2. **Task 2: disconnect and remove servers** - `779b438` (feat)
3. **Task 3: disconnect from server command** - `bfa4876` (feat)

## Decisions Made

See `key-decisions` above.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical functionality] The Connect to Server sheet's Remove skipped the Keychain**
- **Found during:** Task 2
- **Issue:** `ConnectToServerView` removed a saved server with `saved.remove` only, leaving its secrets behind, which contradicts T-23-36.
- **Fix:** It now calls `ServerRowLabel.forget(server, saved: saved)`, the one path that also deletes the secrets.
- **Files modified:** Sources/Shark/Views/Navigation/ConnectToServerView.swift
- **Commit:** 779b438

**2. [Rule 3 - Blocking] `Plan.limiterKey` could not call a main-actor static**
- **Found during:** Task 2
- **Issue:** "call to main actor-isolated static method 'key(for:)' in a synchronous nonisolated context".
- **Fix:** `SFTPTransfers.key(for:)` is `nonisolated static`.
- **Files modified:** Sources/Shark/Services/SFTP/SFTPTransfers.swift
- **Commit:** 779b438

### Adjustments to the plan's wording

- Transfer rows carry a new `serverKey` (set in `run`, `fulfilPromise` and the edit upload row) so `hasRunning(on:)` and `cancelAll(on:)` can find a server's transfers; `TransferOperation.serverKey` is `@ObservationIgnored`.
- The Help bindings are a separate `serverSidebarBindings` array appended to the "Sidebar and path bar" zone under `#if Sparkle`.

**Total deviations:** 2 auto-fixed. **Impact:** no scope change.

## Issues Encountered

- A BSD `sed -i` edit failed; switched to the Edit tool.
- `SFTPIntegrationTests` tearDown now resets the shared bandwidth limit so the disconnect test cannot leak a slow server into later tests.

## Authentication Gates

None.

## Known Stubs

None.

## Threat Mitigations

- **T-23-36 (forgotten server secrets):** `forget` always calls `KeychainStore.deleteAll(for:)`; proven by `testRemoveServerDeletesSecrets`. Both Remove paths (sidebar and Connect sheet) use it.
- **T-23-37 (data loss on disconnect):** the alert defaults to Cancel; `cancelAll(on:)` goes through the 23-08 cancel path and is awaited before the connection closes; `testDisconnectCancelsTransfers` proves no partial file remains.

## Known limits

- A server saved with a home-relative path shows only the inside dot, not the selected style, because the saved path has not been resolved to an absolute one.
- The Servers section hides itself when no server is saved; there is no empty placeholder (per UI-SPEC).

## Human verification items owed

Run in the running app (`bash scripts/run.sh`) with a real server; Remote Login stays off here and is never enabled by the agent:

1. Servers section placement and spacing in both sidebar styles, light and dark; hover, keyboard focus ring and eject hover.
2. Click, middle-click and Command-click open the server; the row spinner and failed triangle show as the connection changes.
3. Eject during a large copy shows the alert with Cancel as the default; Disconnect cancels and leaves no partial file.
4. Remove from Servers removes the row and the server asks for the password again when re-added.
5. Go > Disconnect from Server enables only on a connected server pane and can be rebound in Settings > Shortcuts.
6. Help > Shark Help shows the four server rows.

## Owed at the end of the phase

CHANGELOG, `### User Changelog`, the website Features catalog and the What's New sheet are not changed here; plan 23-15 owns them. User-facing behaviour to cover then: the Servers sidebar section, connection states, eject/Disconnect with the transfer prompt, Remove from Servers, and Go > Disconnect from Server. `REQUIREMENTS.md` is untouched; the orchestrator reconciles SFTP-05 at the end of the phase.

## Next Phase Readiness

Ready for 23-14.

## Self-Check: PASSED

- Files: ServersSidebarSection.swift, ServersSidebarTests.swift and every modified file are present.
- Commits `e172b7e`, `779b438` and `bfa4876` are on main (3 commits since `6b87ac1`).
- `swift build`, `swift build --disable-default-traits` and `swift test` (545 XCTest, 76 swift-testing) pass.
