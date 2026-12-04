---
phase: 23-network-connections-sftp
plan: 04
subsystem: services
tags: [sftp, ssh, connection-state, remote-pane, failure-classification]

requires:
  - phase: 23-01
    provides: SFTPService master and batches, ThrowawaySSHD fixture
  - phase: 23-03
    provides: AskpassServer.wasCancelled(attempt:), the cancel hand-off
provides:
  - "RemoteFailure: one case per UI-SPEC section 6 failure, classified from real OpenSSH 10 / sftp text"
  - "SFTPConnections: main-actor observable per-server connection state (disconnected, connecting, connected, failed)"
  - "SFTPError.cancelledByUser and SFTPService.cancelConnect"
  - "RemoteConnectionStateView and RemoteStatePresentation: the remote pane states with one next step each"
  - "NavigationState.remoteFailure, isRemote, reconnect(), cancelConnecting()"
  - "Remote status-bar and empty-folder wording"
affects: [23-05, 23-06, 23-11, 23-13]

actuals:
  tokens: 18500
  tasks: 3
  commits: 5

tech-stack:
  added: []
  patterns:
    - "RemoteFailure and isRemote are declared unconditionally (not under #if Sparkle) because @Observable does not instrument properties inside #if"
    - "Failures are classified from the text ssh and sftp print, with the host key command built from the server, never from the text"
    - "A pane with a listing keeps it through a silent reconnect; the Connecting state waits 200 ms"

key-files:
  created:
    - Sources/Shark/Services/SFTP/RemoteFailure.swift
    - Sources/Shark/Services/SFTP/SFTPConnections.swift
    - Sources/Shark/Views/Directory/RemoteConnectionStateView.swift
    - Tests/SharkTests/RemoteFailureTests.swift
  modified:
    - Sources/Shark/Services/SFTP/SFTPService.swift
    - Sources/Shark/State/NavigationState.swift
    - Sources/Shark/Views/Directory/DirectoryView.swift
    - Sources/Shark/Views/Directory/DirectoryStateViews.swift
    - Tests/SharkTests/ThrowawaySSHD.swift
    - Tests/SharkTests/SFTPIntegrationTests.swift
    - Sources/Shark/Resources/{en,de,es,fr,pt-BR,ja,zh-Hans,ar}.lproj/Localizable.strings

key-decisions:
  - "Host Key Changed offers Copy Command and Try Again, no Reconnect, because reconnecting cannot succeed until the old key is removed. The ssh-keygen -R command is built from the server (host, or [host]:port) and shell quoted, never taken from ssh's text."
  - "A connection refused while the server was connected before is Connection Lost; the same text on a first attempt is Connection Refused with the port."
  - "Cancel and a user cancel of a sign-in sheet both end as .disconnected(byUser: false), so the sidebar does not flag them as a server problem. Only Disconnect sets byUser: true, and a pane's Reconnect overrides it."
  - "The refused port is formatted with %@ and String(port); %d would print 2,222 in English locales."
  - "The idle-master silent reconnect needed no new code: runBatch already restarts a dead master and SFTPConnections.ensureConnected keeps the pane on its listing while it does."

patterns-established:
  - "One RemoteStatePresentation per UI-SPEC state, built from a RemoteFailure, so the table is unit tested without a view"

requirements-completed: [SFTP-05, SFTP-01]

coverage:
  - id: D1
    description: "A dropped server replaces the listing with Connection Lost, and Reconnect returns the pane to the same folder"
    requirement: SFTP-05
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testDroppedServerShowsStateAndReconnects"
        status: pass
    human_judgment: false
  - id: D2
    description: "Every failure is classified from real ssh and sftp text: refused, lost, not found, timeout, sign-in, host key changed, permission denied, folder missing, unknown"
    requirement: SFTP-05
    verification:
      - kind: unit
        ref: "Tests/SharkTests/RemoteFailureTests.swift#testConnectionRefusedIsRefusedOrLostWhenItWasConnected"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/RemoteFailureTests.swift#testFolderErrorsFromTheBatch"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/RemoteFailureTests.swift#testAnythingElseIsUnknownWithTheLastFiveNonEmptyLines"
        status: pass
    human_judgment: false
  - id: D3
    description: "Host Key Changed builds a shell-quoted ssh-keygen -R command from the server, with hostile host and port forms, and wins over any other text"
    requirement: SFTP-05
    verification:
      - kind: unit
        ref: "Tests/SharkTests/RemoteFailureTests.swift#testChangedHostKeyBuildsAQuotedCommandFromTheServerNotTheText"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/RemoteFailureTests.swift#testHostKeyChangedOffersNoReconnectAndShowsTheCommand"
        status: pass
    human_judgment: false
  - id: D4
    description: "Cancel stops a stuck connect, a sign-in Cancel maps to Not Connected, and the Disconnected pane stays until Reconnect"
    requirement: SFTP-01
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testCancelConnectingStopsAStuckConnect"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testDisconnectedPaneStaysUntilReconnect"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/RemoteFailureTests.swift#testCancelledByUserIsNotConnected"
        status: pass
    human_judgment: false
  - id: D5
    description: "An idle master that expired reconnects silently on the next action"
    requirement: SFTP-05
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testReconnectAfterExit"
        status: pass
    human_judgment: false
  - id: D6
    description: "Each state has its symbol, title, message and buttons; Couldn't Connect carries at most the last 5 lines behind Show Details; Connection Refused names the server and port"
    requirement: SFTP-05
    verification:
      - kind: unit
        ref: "Tests/SharkTests/RemoteFailureTests.swift#testEveryStateHasItsSymbolTitleAndButtons"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/RemoteFailureTests.swift#testOnlyAnUnknownFailureCarriesDetails"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/RemoteFailureTests.swift#testRefusedBodyNamesTheServerAndPort"
        status: pass
    human_judgment: false
  - id: D7
    description: "How the states look and behave in the running app: 44 pt symbol, 150 ms fade, Reduce Motion, 200 ms Connecting delay, status-bar Reconnecting and Reading folder from the server, upload wording of the empty folder, no free-space figure, right-to-left layout"
    requirement: SFTP-05
    verification:
      - kind: manual
        ref: "23-13 human check: remote pane states in light and dark mode, English and Arabic"
        status: pending
    human_judgment: true

duration: 16min
completed: 2026-12-04
status: complete
commits: 5
plan_head_before: 6f6d195f3c4c2929e1e9234303e9254103f83de2
plan_head_after: 55d4ffcca1c12b15e45705a4a524bbdb13da0a9d
---

# Phase 23 Plan 04: Remote pane connection states Summary

A remote pane now says what went wrong and offers one next step: failures are classified from real OpenSSH 10 text into the 11 UI-SPEC section 6 states, connection state is observable per server, and Connecting, Cancel, Reconnect and the silent reconnect all work against the throwaway sshd.

## Performance

- **Duration:** about 16 min of wall clock (969 s from the recorded start)
- **Tasks:** 3 of 3
- **Files:** 18 changed (1007 insertions, 13 deletions), 4 new
- **Tests:** `swift test` runs 457 XCTest tests (4 skipped, 0 failures) and 70 Swift Testing tests, all passing. The baseline before this plan was 440 XCTest tests; the plan added 17 (14 in RemoteFailureTests, 3 integration).

## Accomplishments

- Tracer: with the throwaway sshd stopped, the pane shows Connection Lost; after the sshd restarts on the same port, Reconnect brings back the same folder.
- `RemoteFailure.classify` reads stderr and sftp output; the order of checks is deliberate (host key change first, then lost, refused, not found, timeout, sign-in, then batch-only folder errors, else unknown).
- `SFTPConnections` holds `disconnected(byUser:)`, `connecting`, `connected` and `failed(RemoteFailure)` per server, and a live master is never shown as connecting, so a warm reconnect does not flicker.
- Cancel kills the stuck ssh (ProcessRunner SIGTERMs the child) and surfaces `cancelledByUser`; a Cancel on a sign-in sheet is recognised through `wasCancelled(attempt:)`, closing the 23-03 hand-off.
- `RemoteConnectionStateView` renders all states with the shared anatomy; the host key command and the ssh details are shown verbatim, selectable and left to right.
- Status bar: Reconnecting… and Reading folder from the server… with a small progress view; no free-space figure for a remote folder; the remote empty folder uses the upload wording.
- 33 new strings in all 8 `Localizable.strings` (existing Copy Command, Try Again and Cancel reused).

## Task Commits

1. **Task 1 (tracer): dropped server, Connection Lost, Reconnect** - `236146a` (feat)
2. **Task 2 (TDD): failure classification, cancel and disconnect** - `a75e3c2` (test, RED), `77ebb5e` (feat, GREEN)
3. **Task 3 (TDD): all section 6 states, 200 ms delay, status texts** - `842b814` (test, RED), `55d4ffc` (feat, GREEN)

Tracer gate: the dropped-server end-to-end test (`testDroppedServerShowsStateAndReconnects`) was re-run after the tracer and again in the final suite, and passes, so expansion was not blocked.

## Files Created/Modified

- `Sources/Shark/Services/SFTP/RemoteFailure.swift` - failure enum and classifier
- `Sources/Shark/Services/SFTP/SFTPConnections.swift` - per-server observable state
- `Sources/Shark/Services/SFTP/SFTPService.swift` - `cancelledByUser`, `cancelConnect`, cancel detection in `connect`
- `Sources/Shark/State/NavigationState.swift` - `remoteFailure`, `isRemote`, `reconnect()`, `cancelConnecting()`, remote listing errors classified
- `Sources/Shark/Views/Directory/RemoteConnectionStateView.swift` - presentation table and view
- `Sources/Shark/Views/Directory/DirectoryView.swift` - Connecting delay, state routing, remote status bar
- `Sources/Shark/Views/Directory/DirectoryStateViews.swift` - remote empty-folder wording
- `Tests/SharkTests/ThrowawaySSHD.swift` - stop, restart and wait helpers
- `Tests/SharkTests/SFTPIntegrationTests.swift` - three integration tests
- `Tests/SharkTests/RemoteFailureTests.swift` - 14 unit tests

## Decisions Made

See `key-decisions` above.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Refused port printed as "2,222"**
- **Found during:** Task 3
- **Issue:** `%d` is locale grouped, so a port number read as a quantity.
- **Fix:** key `%@` with `String(port)`.
- **Files modified:** `RemoteConnectionStateView.swift`, 8 `Localizable.strings`
- **Commit:** 55d4ffc

**2. [Rule 3 - Blocking] `@Observable` does not instrument properties declared inside `#if`**
- **Found during:** Task 1
- **Issue:** `NavigationState.remoteFailure` and `isRemote` inside `#if Sparkle` never triggered view updates.
- **Fix:** `RemoteFailure` (the type) and both properties are declared unconditionally; only the classifier and the methods that need ssh stay under `#if Sparkle`. `swift build --disable-default-traits` still compiles.
- **Files modified:** `RemoteFailure.swift`, `NavigationState.swift`
- **Commit:** 236146a

**3. [Rule 2 - Missing critical] Pane Reconnect had to override an earlier Disconnect**
- **Issue:** without it a pane the user disconnected could never reconnect from the pane.
- **Fix:** `SFTPConnections.allowReconnect` (plus `noteDropped`, so the sidebar sees a drop a pane found while listing).
- **Commit:** 236146a

### Process notes (not code deviations)

- The 33 new strings landed in the Task 3 GREEN commit, not one per task, so the Task 1 and 2 commits build with English keys that fall back to the key text; `LocalizationTests` passes at every commit that matters (HEAD).
- Task 2 and 3 followed RED then GREEN as separate commits. Three integration tests and four more unit tests than the plan listed were added.
- Docs, Help, the Features page and the changelog were not touched: 23-03 left them for a later plan and this plan adds no released user-facing feature on its own.

## Hand-offs

- **23-05 / 23-06:** the FSEvents watcher and the remote free-space lookup are still local-only; panes on a remote folder simply hide the free-space figure.
- **23-11:** the sidebar should read `SFTPConnections.shared.state(for:)`; `.disconnected(byUser: false)` after a cancel is intentionally not flagged.
- **23-13:** do the visual check listed in coverage D7.

## Known Stubs

None.

## Threat Flags

None. Untrusted ssh output is only shown through `Text(verbatim:)`, at most the last 5 lines, and the copyable command is built from the saved server and shell quoted.

## Self-Check: PASSED

- Created files exist: `RemoteFailure.swift`, `SFTPConnections.swift`, `RemoteConnectionStateView.swift`, `RemoteFailureTests.swift`.
- Commits 236146a, a75e3c2, 77ebb5e, 842b814 and 55d4ffc are ancestors of HEAD.
- `swift build --disable-default-traits` and `swift build` succeed; `swift test` passes; no ssh master or `sk-*` folder was left over.
