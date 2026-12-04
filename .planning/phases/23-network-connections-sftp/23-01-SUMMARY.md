---
phase: 23-network-connections-sftp
plan: 01
subsystem: services
tags: [sftp, openssh, controlmaster, sshd-fixture, ls-parser]

requires:
  - phase: 22-previous
    provides: NavigationState readDirectory seam, ProcessRunner, FileItem
provides:
  - "ProcessRunner.run(environment:standardInput:)"
  - "SFTPServer, SFTPLocation, SFTPControlPath, SFTPAddress (pure, unit tested)"
  - "LsParser.parse (ls -la to FileItem)"
  - "actor SFTPService: one ssh ControlMaster per server, runBatch, list, homePath, isDirectory, isAlive, disconnect"
  - "NavigationState lists sftp:// folders from the server and keeps them out of recents"
  - "ThrowawaySSHD test fixture and Wave 0 probe results A1-A4"
affects: [23-02, 23-03, 23-07, 23-08]

actuals:
  tokens: 14909
  tasks: 3
  commits: 3

tech-stack:
  added: []
  patterns:
    - "Every SFTP source and test file wrapped whole-file in #if Sparkle"
    - "ssh/sftp stdout and stderr go to 0600 scratch files in the per-launch 0700 control folder, never Pipes"
    - "sftp batch lines built only through SFTPBatch.quote"

key-files:
  created:
    - Sources/Shark/Services/SFTP/SFTPLocation.swift
    - Sources/Shark/Services/SFTP/LsParser.swift
    - Sources/Shark/Services/SFTP/SFTPService.swift
    - Tests/SharkTests/ThrowawaySSHD.swift
    - Tests/SharkTests/SFTPIntegrationTests.swift
    - Tests/SharkTests/SFTPLocationTests.swift
    - Tests/SharkTests/LsParserTests.swift
  modified:
    - Sources/Shark/Services/ProcessRunner.swift
    - Sources/Shark/State/NavigationState.swift
    - Tests/SharkTests/ProcessRunnerTests.swift
    - Sources/Shark/Resources/{en,de,es,fr,pt-BR,ja,zh-Hans,ar}.lproj/Localizable.strings

key-decisions:
  - "SFTPBatch.quote is final as written in Task 1: double quotes with only backslash and double quote escaped. Glob characters are NOT escaped, because probing showed sftp treats double-quoted arguments literally and a backslash before a glob character breaks the match (A2)."
  - "isDirectory compares pwd before and after a best-effort -cd (one cd per call), not against the home path alone, so it works for any path."
  - "FileItem has non-optional dates, so an unparseable ls date becomes .distantPast and dateCreated mirrors dateModified."
  - "Control folder is removable (removeControlDirectory) so test runs leave nothing behind."

patterns-established:
  - "Throwaway sshd fixture: own host key, client key, authorized_keys, known_hosts, -F /dev/null; skipped via XCTSkip when /usr/sbin/sshd is missing"
  - "Remote locations compared as SFTPLocation values, never raw URLs"

requirements-completed: [SFTP-01, SFTP-02]

coverage:
  - id: D1
    description: "A NavigationState on an sftp:// URL lists the throwaway server's folder (spaces, unicode intact) and re-reads the server on every reload"
    requirement: SFTP-02
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testPaneListsRemoteFolder"
        status: pass
    human_judgment: false
  - id: D2
    description: "One ssh ControlMaster per server under concurrent callers, ControlPath within 86 bytes in a 0700 folder, silent reconnect after the master exits"
    requirement: SFTP-01
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testOneMasterPerServerUnderConcurrentCalls"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testReconnectAfterExit"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/SFTPLocationTests.swift#testControlPathStaysWithinTheSocketLimit"
        status: pass
    human_judgment: false
  - id: D3
    description: "Remote paths with newline, CR or NUL are refused before any batch line is written; hostile names (quotes, globs, brackets, backslash) are listed, removed and renamed exactly"
    requirement: SFTP-02
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testNewlineInAPathNeverReachesTheBatch"
        status: pass
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testQuotingAndGlobNames"
        status: pass
    human_judgment: false
  - id: D4
    description: "Address parsing (sftp:// URL, user@host, alias), password dropped, option-like and malformed hosts rejected, canonical URL round trip"
    requirement: SFTP-01
    verification:
      - kind: unit
        ref: "Tests/SharkTests/SFTPLocationTests.swift"
        status: pass
    human_judgment: false
  - id: D5
    description: "ls -la parsing: symlinks, spaces, unicode, year and time dates, dot entries, echo lines, permissions"
    requirement: SFTP-02
    verification:
      - kind: unit
        ref: "Tests/SharkTests/LsParserTests.swift"
        status: pass
    human_judgment: false
  - id: D6
    description: "Remote locations never recorded in Recent Folders or Recents"
    requirement: SFTP-02
    verification: []
    human_judgment: true
    rationale: "The isFileURL guard in NavigationState.reloadCurrentDirectory is covered only indirectly (the integration test passes through it); no test asserts RecentFoldersService stays empty. A reviewer should confirm, or a later plan adds the assertion."

duration: 30min
completed: 2026-12-04
status: complete
plan_head_before: b6c5062eae7ce817223722dd83f26c7f6eaf1ca9
plan_head_after: e6f8ee72c5c96acf3778e70467674dab5d1b7b7d
commits: 3
---

# Phase 23 Plan 01: SFTP engine and remote listing Summary

**System OpenSSH engine: one `ssh -fNM` ControlMaster per server, `sftp -b -` batches over it, a pure `ls -la` parser, and a NavigationState branch that lists a throwaway sshd's folder end to end.**

## Performance

- **Duration:** about 30 min (the sandbox clock jumped during the run, so this is an estimate)
- **Tasks:** 3
- **Files:** 18 changed (7 new Swift sources/tests, 3 modified Swift files, 8 Localizable.strings)

## Accomplishments

- A `NavigationState` opened on `sftp://user@127.0.0.1:port/path` lists the server folder as `FileItem`s and reads the server again on every reload (SFTP-02).
- `SFTPService` actor: lazily created per-launch `0700` control folder under `DARWIN_USER_TEMP_DIR`, ControlPath at most 86 bytes (asserted), concurrent callers share one in-flight master start, silent reconnect when `ssh -O check` fails.
- Pure, unit-tested `SFTPAddress` (three locked address forms, password dropped, `-`-prefixed and whitespace hosts rejected), `SFTPLocation` (canonical URL round trip), `LsParser`.
- `ThrowawaySSHD` fixture (user-level sshd on a random loopback port, own keys and known_hosts) with 10 integration tests; skipped when `/usr/sbin/sshd` is absent.
- `swift test`: 406 tests, 4 skipped (not SFTP), 0 failures. `swift build --disable-default-traits` compiles.

## Task Commits

1. **Task 1: list a remote folder in a pane (tracer)** - `9023a4e` (feat)
2. **Task 2: address parsing and ls -la parser with unit tests** - `a33d72d` (feat)
3. **Task 3: probes, home and symlink resolution, quoting, ProcessRunner tests** - `e6f8ee7` (feat)

**Plan metadata:** committed separately (docs: complete plan).

Tracer gate: `<verify>` is automated-only and `human_verify_mode` is end-of-phase, so it was re-run after Task 1 (passed) and the plan expanded.

## Wave 0 probe results

Run against OpenSSH_10.3p1 (macOS 26.6.2) through the throwaway sshd. Plans 23-07 and 23-08 should read this.

- **A1 (recursive preserve): CONFIRMED.** `put -r -p` and `get -r -p` keep file modes (0751 stayed 0751), folder modes (0750), and mtimes (to the second, for files and folders). Ownership is not touched.
- **A2 (quoting and globs): CONFIRMED, with a correction to the plan's assumption.** Inside double quotes sftp does NOT expand `*`, `?` or `[`: `rm "dir/f*"` removed only the file literally named `f*` while `fa` and `fb` stayed; with no literal match it fails ("No such file or directory") and expands nothing. Backslash-escaping glob characters is WRONG: `"f\*"` and `"br\[a]cket"` fail to match. The only escapes needed are `\\` for backslash and `\"` for a quote (a name containing a backslash needs `\\`; a single `\` fails). `ls`, `rm`, `rename`, `mkdir` and `rmdir` all work on names with spaces, quotes, `*`, `?`, `[`, `]` and backslashes. `SFTPBatch.quote` therefore stays exactly "double quote, escape `\` and `"`", with a test pinning the exact form.
- **A3 (put over read-only file): CONFIRMED.** `put` exits status 1 and stderr is `dest open "<path>": Permission denied`; the remote file is left unchanged. The UI can show the stderr line as is.
- **A4 (download progress by size polling): CONFIRMED.** A 20 MB `get` throttled with `-l 160000` showed 37 partial sizes in 38 polls at 25 ms; the destination file grows during the transfer, so polling its size can drive a progress bar. Unthrottled loopback transfers finish in well under a second.
- **A8 (real askpass prompt strings): NOT PROBED here, by plan.** The master is BatchMode in this plan and no askpass helper exists. Hand-off: plan 23-03 must log the real prompts (password, passphrase, keyboard-interactive, host key) once its helper exists.

Other findings recorded for later plans:

- `sftp ls -la <dir>` prints each name with the full listed path as a prefix (`/path/to/dir/name`), and `.`/`..` as `<dir>/.` and `<dir>/..`; the parser keeps only the last path component. The link-count column is `?`.
- `ls -la` shows symlinks as plain `l` lines with no `->` target (parser also tolerates one).
- `-cd` resolves symlinks and prints the real path (`/private/var/...` for `/var/...`); `isDirectory` therefore compares before and after.
- A `get` of a symlink-to-directory is not probed here; 23-07 should decide that.

## Files Created/Modified

- `Sources/Shark/Services/ProcessRunner.swift` - `environment` (merged over Shark's) and `standardInput` (written off-thread, `F_SETNOSIGPIPE` so an early-exiting tool cannot kill Shark)
- `Sources/Shark/Services/SFTP/SFTPLocation.swift` - `SFTPServer`, `SFTPLocation`, `SFTPControlPath`, `SFTPAddress`
- `Sources/Shark/Services/SFTP/LsParser.swift` - pure `ls -la` parser
- `Sources/Shark/Services/SFTP/SFTPService.swift` - `SFTPError`, `SFTPBatch.quote`, `actor SFTPService`
- `Sources/Shark/State/NavigationState.swift` - sftp branch in the production `readDirectory`, `isFileURL` guards for recents and `ensureAccess`
- `Sources/Shark/Resources/*.lproj/Localizable.strings` - the three address validation messages in all 8 languages
- `Tests/SharkTests/ThrowawaySSHD.swift`, `SFTPIntegrationTests.swift`, `SFTPLocationTests.swift`, `LsParserTests.swift`, `ProcessRunnerTests.swift`

## Decisions Made

See `key-decisions` above. In short: keep quoting minimal (probe-driven), compare cwd before and after for `isDirectory`, `.distantPast` for unparseable dates.

## Deviations from Plan

**1. [Rule 3 - Blocking] `FileItem` dates are non-optional**
- **Found during:** Task 2
- **Issue:** The plan says an unparseable date leaves `dateModified` nil and `dateCreated` nil; `FileItem.dateModified`/`dateCreated` are non-optional `Date`.
- **Fix:** Unparseable dates become `.distantPast`; `dateCreated` mirrors `dateModified` so a Created sort still orders sensibly. The entry is never dropped.
- **Files modified:** `Sources/Shark/Services/SFTP/LsParser.swift`
- **Committed in:** `a33d72d`

**2. [Rule 2 - Missing critical] Localizable.strings entries for the new validation messages**
- **Found during:** Task 2
- **Issue:** `LocalizationTests` requires every language to carry the same keys, and the plan routes the messages through `L10n.text`.
- **Fix:** Added the three messages to all 8 `Localizable.strings` with translations (not listed in the plan's `files_modified`).
- **Committed in:** `a33d72d`

**3. [Rule 2 - Missing critical] Home location listing, `ensureAccess` guard, control-folder cleanup**
- **Issue:** `SFTPLocation` allows an empty (home) path, so `list` would otherwise throw; `ensureAccess` ran on remote URLs; test runs left `sk-*` folders in the user temp dir.
- **Fix:** `list` resolves the home path first (Task 3); `ensureAccess` only for file URLs; `removeControlDirectory()` used in test teardown.
- **Committed in:** `9023a4e`, `e6f8ee7`

**4. [Plan assumption corrected] Glob escaping not added to `SFTPBatch.quote`**
- The plan said to add backslash glob escaping if the A2 probe showed expansion inside quotes. It showed the opposite, so quoting is unchanged (see A2).

**5. Extra tests beyond the plan list:** `testOneMasterPerServerUnderConcurrentCalls`, `testNewlineInAPathNeverReachesTheBatch`, `testQuoteIsExactlyDoubleQuotesWithBackslashAndQuoteEscaped`, and a SIGPIPE-safety test in `ProcessRunnerTests`.

**Total deviations:** 3 auto-fixed (1 blocking, 2 missing critical), 1 plan assumption corrected by probe. No scope creep.

## Issues Encountered

- A scratch probe test left two orphan `ssh` masters and two control folders in the user temp dir; killed and removed by hand. The committed tests disconnect and remove their folder.
- Pre-existing build warnings (Archive extraction capture, `nonisolated(unsafe)`, test files) are unrelated and untouched.

## Known Stubs

None.

## Threat Flags

None beyond the plan's threat model. T-23-01 (option injection: `--` before destination, `-` prefix rejected, tested), T-23-02 (batch injection: `unsafePath`, tested end to end), T-23-03 (0700 per-launch control folder, 86-byte assertion, tested), T-23-04 (names are data; last component only, `.`/`..` dropped) are all mitigated.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness

- Ready for 23-02 (saved servers, Connect to Server UI, remote mode state): `SFTPAddress`, `SFTPLocation`, `SFTPService.list/homePath/isDirectory` are in place.
- 23-03 owns the askpass helper and must replace `BatchMode=yes` on the master and record the A8 prompt strings.
- 23-07 and 23-08 should read the Wave 0 probe results above (quoting rule, `-p` behaviour, read-only error text, size polling).

## Self-Check: PASSED

- All seven created source/test files exist; commits `9023a4e`, `a33d72d`, `e6f8ee7` are on `main`.
- `swift test`: 406 tests, 0 failures (4 skipped, unrelated). `swift build --disable-default-traits`: Build complete.
- Acceptance greps: `standardInput`/`environment` in ProcessRunner, `SFTPService.shared.list` and `isFileURL` in NavigationState, `ControlMaster=no`, `droppedPassword`, `isSymlink`, `func homePath`, `func testQuotingAndGlobNames` all present.

---
*Phase: 23-network-connections-sftp*
*Completed: 2026-12-04*
