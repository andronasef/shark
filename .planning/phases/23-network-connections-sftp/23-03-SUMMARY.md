---
phase: 23-network-connections-sftp
plan: 03
subsystem: services
tags: [sftp, askpass, keychain, host-key, ssh]

requires:
  - phase: 23-01
    provides: SFTPService master and batches, ThrowawaySSHD fixture
  - phase: 23-02
    provides: Connect to Server, saved servers, remote tabs
provides:
  - "Launcher @main: Shark's own binary answers ssh as SSH_ASKPASS, before AppKit starts"
  - "AskpassServer / AskpassHelper: owner-only Unix socket, per-attempt token, JSON lines"
  - "AskpassClassifier: host key, passphrase, password and code prompts, read from the real OpenSSH 10 text"
  - "AskpassBroker: prompt queue, 5-prompt cap, silent Keychain supply, commit only after a successful connect"
  - "KeychainStore (SecretStoring) with per-server accounts and deleteAll(for:)"
  - "CredentialSheet and HostKeySheet, attached through AskpassSheetModifier in ContentView"
affects: [23-04, 23-11, 23-13]

actuals:
  tokens: 16250
  tasks: 3
  commits: 4

tech-stack:
  added: []
  patterns:
    - "Secrets travel only socket -> helper stdout -> ssh; the per-attempt token and socket path are the only askpass values in the ssh child's environment"
    - "The registered attempt and server are authoritative; what the helper claims in the request is ignored"
    - "Broker takes an injectable SecretStoring and sheet presenter, so tests touch no Keychain and no UI"

key-files:
  created:
    - Sources/Shark/Launcher.swift
    - Sources/Shark/Services/SFTP/Askpass/AskpassIPC.swift
    - Sources/Shark/Services/SFTP/Askpass/AskpassClassifier.swift
    - Sources/Shark/Services/SFTP/Askpass/AskpassBroker.swift
    - Sources/Shark/Services/SFTP/KeychainStore.swift
    - Sources/Shark/Views/Navigation/AskpassSheets.swift
    - Tests/SharkTests/AskpassIntegrationTests.swift
    - Tests/SharkTests/AskpassClassifierTests.swift
    - Tests/SharkTests/AskpassBrokerTests.swift
  modified:
    - Sources/Shark/SharkApp.swift
    - Sources/Shark/Services/SFTP/SFTPService.swift
    - Sources/Shark/Views/ContentView.swift
    - Tests/SharkTests/ThrowawaySSHD.swift
    - Sources/Shark/Resources/{en,de,es,fr,pt-BR,ja,zh-Hans,ar}.lproj/Localizable.strings

key-decisions:
  - "Launcher path (A5): a `@main enum Launcher` calling `SharkApp.main()` works. No second executable target was needed. The askpass branch is under #if Sparkle, so the App Store build always goes straight to SharkApp.main()."
  - "After the user cancels one prompt, every later prompt of that attempt is cancelled without a sheet. Probing showed ssh asks a refused password up to 3 times even when the helper exits non-zero, so a bare non-zero exit does not end the attempt for password prompts."
  - "The broker keys Keychain accounts and sheet text on the registered server (`user@host:port`), not on the helper's claim."
  - "A sheet still open when its ssh process ends (kill, timeout) is closed by finish(), so no sheet outlives its attempt."

patterns-established:
  - "AskpassHandling is the only seam between SFTPService and whatever answers prompts"

requirements-completed: [SFTP-01]

coverage:
  - id: D1
    description: "A passphrase-protected key connects through Shark's own helper binary: ssh asks, the helper forwards over the socket, the handler answers, and exactly one 'Enter passphrase for' prompt is seen"
    requirement: SFTP-01
    verification:
      - kind: integration
        ref: "Tests/SharkTests/AskpassIntegrationTests.swift#testPassphraseKeyConnectsThroughHelper"
        status: pass
    human_judgment: false
  - id: D2
    description: "Cancelling a prompt ends the attempt after one prompt, in about 1.5 s, with no loop"
    requirement: SFTP-01
    verification:
      - kind: integration
        ref: "Tests/SharkTests/AskpassIntegrationTests.swift#testCancelEndsAttempt"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/AskpassBrokerTests.swift#testAfterACancelLaterPromptsOfTheAttemptShowNoSheet"
        status: pass
    human_judgment: false
  - id: D3
    description: "An unknown host key raises one prompt carrying the fixture's SHA256 fingerprint; answering yes writes the [host]:port entry to known_hosts"
    requirement: SFTP-01
    verification:
      - kind: integration
        ref: "Tests/SharkTests/AskpassIntegrationTests.swift#testUnknownHostKeyTrustWritesKnownHosts"
        status: pass
    human_judgment: false
  - id: D4
    description: "A changed host key is refused by ssh (REMOTE HOST IDENTIFICATION HAS CHANGED) before any prompt, so there is no accept path"
    requirement: SFTP-01
    verification:
      - kind: integration
        ref: "Tests/SharkTests/AskpassIntegrationTests.swift#testChangedHostKeyIsRefused"
        status: pass
    human_judgment: false
  - id: D5
    description: "Prompt classification (host key with fingerprint, passphrase, password, code) and the broker rules: 5-prompt cap, silent saved secret, rejected-secret and wrong-secret captions, remember committed only on success, codes never stored, passphrase bound to its server"
    requirement: SFTP-01
    verification:
      - kind: unit
        ref: "Tests/SharkTests/AskpassClassifierTests.swift"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/AskpassBrokerTests.swift"
        status: pass
    human_judgment: false
  - id: D6
    description: "Keychain store saves, updates, reads and deletes generic-password items, including deleteAll(for:)"
    requirement: SFTP-01
    verification:
      - kind: unit
        ref: "Tests/SharkTests/AskpassBrokerTests.swift#testKeychainRoundTripUsesATestServiceName"
        status: pass
    human_judgment: false
  - id: D7
    description: "Look and behaviour of the credential and host-key sheets (UI-SPEC sections 2 and 3: layout, Return and Esc, focus, VoiceOver, Dock bounce) and that the app still launches normally through Launcher"
    requirement: SFTP-01
    verification: []
    human_judgment: true
    rationale: "No test drives the sheets, and the app was not relaunched in this run (scripts/run.sh would replace the user's running Shark). The visual check is planned for 23-13."

duration: 50min
completed: 2026-12-04
status: complete
plan_head_before: 8538e4ff1d21e88eb8447905f83fad48a32e62ce
plan_head_after: 9502c8464e13840e8134291d49e02825da34ad79
commits: 4
---

# Phase 23 Plan 03: Native ssh prompts through Shark's askpass helper Summary

**Shark's own binary answers ssh as SSH_ASKPASS over an owner-only, token-checked Unix socket; the app shows native password, passphrase, code and host-key sheets, supplies Keychain secrets silently, and writes a remembered secret only after a successful connect.**

## Performance

- **Duration:** about 50 min (the start time was not recorded, so this is an estimate)
- **Tasks:** 3 (plus one follow-up fix commit)
- **Files:** 21 changed, 1337 insertions across the four commits (9 new Swift files, 5 modified Swift files, 8 Localizable.strings)

## Accomplishments

- **End to end.** `swift test` runs a real ssh against the throwaway sshd with a passphrase-protected key. ssh starts `.build/debug/Shark` as SSH_ASKPASS, the helper reaches the app over the socket, and the key connects. No terminal, no second app instance.
- **Host keys.** An unknown key is shown with its SHA256 fingerprint, and trusting it makes ssh itself write `known_hosts`. A changed key is refused by ssh before any prompt, so there is nothing to accept.
- **Secrets.** Keychain write happens in `finish(succeeded: true)` only, only for password and passphrase prompts ticked "Remember in Keychain". Codes are never stored. Passphrase accounts include the server, so another server cannot ask for them.
- **Sheets.** `CredentialSheet` and `HostKeySheet` follow UI-SPEC sections 2 and 3: server prompt text only through `Text(verbatim:)` capped at 120 characters, Cancel as the Return and Esc default for host keys, Trust and Connect without a shortcut.
- `swift build`, `swift build --disable-default-traits` and `swift test` are green: **440 tests, 4 skipped (the same 4 unrelated skips as before), 0 failures.**

## Task Commits

1. **Task 1: askpass helper end to end (tracer)** - `8947025` (feat)
2. **Task 2: classifier, broker and Keychain store** - `9882d9d` (feat)
3. **Task 3: credential and host-key sheets, host-key integration tests, strings** - `81d0be1` (feat)
4. **Follow-up: stop asking after a cancelled prompt** - `9502c84` (fix)

Tracer gate: `<verify>` is automated-only and `human_verify_mode` is end-of-phase, so `swift build && swift test --filter AskpassIntegrationTests` was re-run after Task 1 (2 tests passed, none skipped) and the plan expanded.

## Probe results

### A5: Launcher path taken

`@main enum Launcher { static func main() }` in `Sources/Shark/Launcher.swift` calls `SharkApp.main()`; the `@main` attribute was removed from `SharkApp`. It compiles in both trait configurations and the helper branch runs (the integration tests prove it). The fallback second executable target was not needed. The normal GUI launch through `SharkApp.main()` was **not run** in this session (see D7).

### A8: real prompt strings (OpenSSH_10.3p1, macOS 26.6.2, argv[1] of the helper)

- **Passphrase:** `Enter passphrase for key '<absolute path>': ` (quotes around the path, trailing space). Seen through the real helper.
- **Unknown host key:**
  ```
  The authenticity of host '[127.0.0.1]:52896 ([127.0.0.1]:52896)' can't be established.
  ED25519 key fingerprint is: SHA256:r8eumc0h0y6AEPjIN9/lC6AjaG75VlXT6qa9lJBTKsU
  This key is not known by any other names.
  Are you sure you want to continue connecting (yes/no/[fingerprint])? 
  ```
  Note the colon after "is" and the extra "This key is not known by any other names." line. The plan's sample pattern (`key fingerprint is SHA256:...`) did not match this; the classifier accepts both forms.
- **Password:** `andrew@127.0.0.1's password: ` (`user@host's password: `, trailing space). Probed with a scratch sshd and a logging askpass script, not the Shark helper.
- **Keyboard-interactive / verification code:** not producible on the fixture (macOS sshd without PAM offers no keyboard-interactive). These prompts are server text, so they fall to the code case by design.

### A10: cancel behaviour

- **Passphrase prompt:** a non-zero helper exit gives exactly one prompt, ssh fails, and the attempt ends in about 1.5 s (`testCancelEndsAttempt`).
- **Password prompt:** a non-zero exit does **not** end the attempt. ssh asked the same password prompt 3 times in a row (NumberOfPasswordPrompts) against a scratch sshd. This is why the broker remembers a cancel per attempt and cancels the rest without a sheet (key decision above, covered by a unit test). The password path was probed with ssh directly, not through the full app.
- **Host key prompt:** one prompt, then "Host key verification failed." (scratch probe).

## Files Created/Modified

- `Sources/Shark/Launcher.swift` - entry point; askpass mode under `#if Sparkle`
- `Sources/Shark/Services/SFTP/Askpass/AskpassIPC.swift` - request/reply types, `AskpassHandling`, `AskpassServer` (AF_UNIX, 0600 socket, peer uid check, constant-time token compare, 64 KB cap), `AskpassHelper`
- `Sources/Shark/Services/SFTP/Askpass/AskpassClassifier.swift` - `AskpassKind`, classifier, account names, `AskpassTarget`
- `Sources/Shark/Services/SFTP/Askpass/AskpassBroker.swift` - the main-actor broker and sheet model
- `Sources/Shark/Services/SFTP/KeychainStore.swift` - `SecretStoring`, `KeychainStore`
- `Sources/Shark/Services/SFTP/SFTPService.swift` - handler and executable setters, per-attempt token and environment, `finish` callbacks, `wasCancelled(attempt:)`
- `Sources/Shark/Views/Navigation/AskpassSheets.swift` - sheets and `AskpassSheetModifier`
- `Sources/Shark/Views/ContentView.swift` - one `.modifier(AskpassSheetModifier())` under `#if Sparkle`
- `Sources/Shark/SharkApp.swift` - `@main` removed; the handler is wired in `applicationDidFinishLaunching`
- `Tests/SharkTests/ThrowawaySSHD.swift` - `clientKeyPassphrase`, `hostKeyFingerprint`, `poisonKnownHosts()`

## Decisions Made

See `key-decisions`. In short: Launcher over a second target; cancel is remembered per attempt; the registered server is trusted over the helper's claim; `finish` closes stale sheets.

## Deviations from Plan

**1. [Rule 1 - Bug] Host-key fingerprint pattern did not match real ssh**
- **Found during:** Task 1 probe (A8)
- **Issue:** The plan's `key fingerprint is SHA256:...` pattern and test string lack the colon OpenSSH 10 prints ("is: SHA256:...").
- **Fix:** Pattern `(\S+) key fingerprint is:? (SHA256:\S+?)\.?\s`, with a test on the real text and one on the older form.
- **Committed in:** `9882d9d`

**2. [Rule 1 - Bug] Cancel did not end a password attempt**
- **Found during:** A10 probe
- **Issue:** ssh re-asks a refused password 3 times despite a non-zero helper exit, which would reopen the sheet after Cancel, against UI-SPEC section 2.
- **Fix:** Per-attempt `cancelled` flag in the broker; later prompts are cancelled with no sheet. Unit test added.
- **Committed in:** `9502c84`

**3. [Rule 2 - Missing critical] Server identity taken from the registered attempt**
- **Found during:** Task 2
- **Issue:** The plan's request carries `server` from the helper's environment; a caller could pair a valid token with another server's name and read that server's saved secret (T-23-09, T-23-12).
- **Fix:** `AskpassServer` overwrites `server` and `attempt` with the values registered for the token. Keychain accounts use that label.
- **Committed in:** `9882d9d`

**4. [Rule 2 - Missing critical] Sheet closed when its attempt ends; localized strings; peer check**
- `finish()` resolves a sheet still open for the attempt, the 17 new strings were added to all 8 `Localizable.strings` (not in the plan's file list; `LocalizationTests` requires them), and the socket also checks the peer's uid. Committed in `9882d9d` and `81d0be1`.

**5. [Plan placement] Fixture helpers added earlier than listed**
- `hostKeyFingerprint` and `poisonKnownHosts()` were added to `ThrowawaySSHD` in Task 1's commit; Task 3's tests use them.

**6. [Process] Commits made on `main`**
- As in 23-01 and 23-02, the orchestrator dispatched this run sequentially on `main` with `branching_strategy: none`. Nothing was reset, stashed, pushed or tagged.

**Total deviations:** 4 auto-fixed (2 bugs, 2 missing critical), 2 notes. No scope creep.

## Issues Encountered

- Swift 6 forbids `NSLock.lock()` in async contexts; the server's cancelled-set update moved to a synchronous method and the test stub uses `OSAllocatedUnfairLock`.
- `swift build --disable-default-traits` overwrites `.build/debug/Shark` with a binary that has no askpass branch, so always finish with a default `swift build` before the integration tests (a skipped or failing askpass test after a no-trait build is not a regression).

## Known Stubs

None.

## Threat Flags

None beyond the plan's threat model. T-23-09 (socket 0600 in the 0700 folder, peer uid, token per attempt compared in constant time, malformed or oversize input cancelled, token dropped at attempt end), T-23-10 (secrets never in argv or logs; the ssh child env holds only the socket path and token; Keychain write after success only, codes never), T-23-11 (fingerprint shown, Cancel is the Return and Esc default, changed key refused: integration tested), T-23-12 (server-bound passphrase accounts, verbatim and capped prompt text), T-23-13 (classified by text, 5-prompt cap, cancel remembered) are mitigated. Residual: the per-attempt token sits in the ssh child's environment, readable by the same user; it only works for that attempt, over a socket that only this user can reach.

## User Setup Required

None.

## Hand-offs

- **23-04:** the plan asks for `SFTPError.cancelledByUser`. It was not added here. `AskpassServer.wasCancelled(attempt:)` and `SFTPService.wasCancelled(attempt:)` exist, but the attempt id is not yet surfaced to the caller of `ensureConnected`; 23-04 must thread it (for example by throwing from `connect` when `wasCancelled`). Failed connects still throw `connectFailed(status:stderr:)`.
- **23-11:** `KeychainStore.deleteAll(for:)` is ready for Remove from Servers.
- **23-13:** human check of both sheets in light and dark mode, Return and Esc, VoiceOver, and a normal app launch.
- **Before the release tag:** user-facing docs (Help, Features page, CHANGELOG, What's New) are not touched by this plan.

## Self-Check: PASSED

- Created files exist: Launcher.swift, AskpassIPC.swift, AskpassClassifier.swift, AskpassBroker.swift, KeychainStore.swift, AskpassSheets.swift and the three test files.
- Commits `8947025`, `9882d9d`, `81d0be1`, `9502c84` are on `main` (4 commits since `8538e4f`).
- Acceptance checks: `Launcher.swift` present; no `@main` left in `SharkApp.swift`; `SSH_ASKPASS_REQUIRE` in `SFTPService.swift`; `kSecClassGenericPassword` in `KeychainStore.swift`; `setAskpassHandler` in `SharkApp.swift`; `Askpass` in `ContentView.swift`; `Trust and connect?` and `Text(verbatim:` in `AskpassSheets.swift`.
- `swift test`: 440 tests, 4 skipped, 0 failures; all four `AskpassIntegrationTests` executed, none skipped. Both `swift build` configurations compile. No orphan ssh masters or `sk-*` folders were left behind.

---
*Phase: 23-network-connections-sftp*
*Completed: 2026-12-04*
