---
phase: 23-network-connections-sftp
plan: 15
subsystem: docs
tags: [sftp, website, changelog, design, product, backstops, app-store]

requires:
  - phase: 23-network-connections-sftp
    provides: SFTP-01..05 as built by plans 23-01..23-14
provides:
  - Servers (SFTP) group in the website features catalog, revised connect-to-server and local-volumes entries, revised llms.txt
  - PRODUCT.md remote-connections constraint, CHANGELOG Unreleased User Changelog, DESIGN.md section 9 Servers
  - Env-gated 100,000-entry listing backstop and a 200-host ssh-config backstop
  - Binary proof that the App Store build ships no SFTP
affects: [release tagging (WhatsNew, version bump), phase verification, verify-work]

actuals:
  tokens: 14000
  tasks: 3
  commits: 3

tech-stack:
  added: []
  patterns:
    - "Public SFTP claims are written from the plan SUMMARYs and the shipped HelpView bindings, and every one is marked DMG and Homebrew only"

key-files:
  created: []
  modified:
    - website/src/data/features.ts
    - website/src/pages/llms.txt.ts
    - PRODUCT.md
    - CHANGELOG.md
    - DESIGN.md
    - Tests/SharkTests/SFTPIntegrationTests.swift
    - Tests/SharkTests/SSHConfigHostsTests.swift

key-decisions:
  - "The features catalog says Reload, not a bare shortcut, for re-reading a server folder; UI-SPEC names the command and the 23 SUMMARYs never record a test of the key itself"
  - "Tab and window titles are documented with an em dash (folder — host), as the English Localizable.strings key reads, not the hyphen the plan text used"
  - "The 100k backstop is left as a pure integration test (no code change): it passes, so no fix in SFTPService or LsParser was needed"

patterns-established:
  - "Backstop tests that are slow to set up are gated by an environment variable and skip by default, so the default suite stays fast"

requirements-completed: [SFTP-01, SFTP-02, SFTP-03, SFTP-04, SFTP-05]

coverage:
  - id: D1
    description: "Website Features page has a Servers (SFTP) group marked DMG and Homebrew only; connect-to-server, local-volumes and llms.txt no longer deny a remote client"
    requirement: SFTP-01
    verification:
      - kind: other
        ref: "cd website && npm run build; grep SFTP website/dist/features/index.html and website/dist/llms.txt (4 matches each); old denial sentences absent"
        status: pass
    human_judgment: true
    rationale: "The page layout at desktop (about 1280 px) and mobile (about 390 px) widths needs a person; only the build and the text were checked."
  - id: D2
    description: "Every serverDragBindings and serverSidebarBindings line in HelpView has a matching statement in the Servers group"
    verification:
      - kind: other
        ref: "manual diff of HelpView.swift lines 21-45 against the sftp-transfers and sftp-sidebar entries"
        status: pass
    human_judgment: false
  - id: D3
    description: "PRODUCT.md describes SFTP through the system OpenSSH as DMG and Homebrew only, with SMB, AFP and NFS still mounted by macOS"
    verification:
      - kind: other
        ref: "grep -c OpenSSH PRODUCT.md = 1; grep -c 'does not implement SMB, AFP, NFS, SFTP' PRODUCT.md = 0"
        status: pass
    human_judgment: false
  - id: D4
    description: "CHANGELOG Unreleased starts with a 4-bullet User Changelog and extract-release-notes --user-only prints only those bullets"
    verification:
      - kind: other
        ref: "bash scripts/extract-release-notes.sh Unreleased --user-only: 4 bullets, 0 headings"
        status: pass
    human_judgment: false
  - id: D5
    description: "DESIGN.md section 9 Servers (SFTP) records the UI-SPEC measurements and interaction rules"
    verification:
      - kind: other
        ref: "grep -c '^## 9\\. Servers' DESIGN.md = 1"
        status: pass
    human_judgment: false
  - id: D6
    description: "A 100,000-entry server folder lists completely in a pane and a config with 200 hosts yields all 200 suggestions"
    verification:
      - kind: integration
        ref: "Tests/SharkTests/SFTPIntegrationTests.swift#testLargeFolderListing (SHARK_LARGE_SFTP=1)"
        status: pass
      - kind: unit
        ref: "Tests/SharkTests/SSHConfigHostsTests.swift#testTwoHundredHosts"
        status: pass
    human_judgment: false
  - id: D7
    description: "The App Store build contains no SFTPService and no Disconnect from Server; the default build contains SFTPService; swift test is green"
    verification:
      - kind: other
        ref: "strings on the --disable-default-traits binary: 0 matches; default binary: 3 matches of SFTPService"
        status: pass
      - kind: unit
        ref: "swift test: 550 XCTest (5 skipped) and 76 swift-testing, 0 failures; swift test --disable-default-traits: 389 XCTest (4 skipped), 0 failures"
        status: pass
    human_judgment: false
  - id: D8
    description: "End-of-phase manual checks in the running app, light and dark mode"
    verification: []
    human_judgment: true
    rationale: "bash scripts/run.sh would replace the user's running Shark and re-sign it, a real server is needed (Remote Login stays off), and the checks are visual or involve real drag sessions, Quick Look panels and alerts. Listed below for a person."

duration: 15min
completed: 2026-12-04
status: complete
plan_head_before: b32425dfeeb9c4e7f6db6c9e5556e98e8d02ffb7
plan_head_after: 6026a5d1bc2985e9a5a2b1b1fd05f1b87822f5a0
commits: 3
---

# Phase 23 Plan 15: Docs, backstops and phase gate Summary

**Public docs for SFTP (Servers feature group, llms.txt, PRODUCT, DESIGN section 9, Unreleased User Changelog), a 100,000-entry listing backstop, a 200-host backstop, and binary proof that the App Store build ships no SFTP.**

## Performance

- **Duration:** about 15 min
- **Completed:** 2026-12-04
- **Tasks:** 3
- **Files modified:** 7

## Accomplishments

- The website catalog has a `servers` group (title "Servers (SFTP)", marked DMG and Homebrew only) with eight entries: connect, browse, transfers, edit, Quick Look, sidebar, file operations, and terminal, Inspector and search. `connect-to-server` and `local-volumes` no longer deny a remote client, and `llms.txt` says Shark browses SFTP servers through the system OpenSSH in those versions. The home page has no server claims and was left alone.
- PRODUCT.md, CHANGELOG.md (User Changelog, Added, Changed, Fixed under `[Unreleased]`) and DESIGN.md section 9 record what shipped. `extract-release-notes.sh Unreleased --user-only` prints exactly the 4 User Changelog bullets.
- The 100,000-entry backstop passes: 100,000 entries listed, no error, not loading. Elapsed time was 45.4 s in a debug build over loopback. A separate temporary timing of `LsParser.parse` on 100,000 lines took 2.0 s, so parsing is not the cost. The rest is `sftp ls -la`, the sshd and `NavigationState` in a debug build. It was not profiled further, and a release-build timing is left to the human pass.
- The 200-host backstop (`testTwoHundredHosts`) returns exactly the 200 names and no wildcard, with `Host *` and `Host *.internal` in the config.
- App Store exclusion: `strings` on the `--disable-default-traits` binary finds 0 matches for `SFTPService` or `Disconnect from Server`; the default binary finds 3 matches for `SFTPService`, so the negative check is not vacuous. Both builds write the same product path, so they were run in that order.

## Task Commits

1. **Task 1: website features and llms.txt** - `63ed551` (docs)
2. **Task 2: PRODUCT, CHANGELOG, DESIGN** - `7f4c76e` (docs)
3. **Task 3: backstop tests** - `6026a5d` (test)

**Plan metadata:** the SUMMARY commit that follows this file (docs).

## Files Created/Modified

- `website/src/data/features.ts` - `servers` group, rewritten `connect-to-server`, revised `local-volumes`
- `website/src/pages/llms.txt.ts` - the install sentence now describes SFTP in the DMG and Homebrew versions
- `PRODUCT.md` - Operating Context, Shipped, trash constraint, remote-connections bullet
- `CHANGELOG.md` - Unreleased User Changelog, Added, Changed, Fixed
- `DESIGN.md` - `## 9. Servers (SFTP)`
- `Tests/SharkTests/SFTPIntegrationTests.swift` - `testLargeFolderListing`
- `Tests/SharkTests/SSHConfigHostsTests.swift` - `testTwoHundredHosts`

## Decisions Made

- Claims were checked against the plan SUMMARYs and the HelpView bindings. Wording changes from the plan text: "Reload" instead of a ⌘R claim (UI-SPEC names ⌘R, no SUMMARY records a test of the key); the catalog says server folders show no thumbnails or hover previews, because 23-06 removed them; Delete Permanently carries the ⌘⌫ shortcut that 23-09 wired into the File menu slot. Nothing from the plan's list was dropped.
- The tab and window title is written with an em dash, as the English strings catalog has it.
- No app code changed: the 100k listing passed, so SFTPService and LsParser stay as they are.
- `WhatsNew.swift`, the app version, tags and REQUIREMENTS.md were not touched, as instructed.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] `npm --prefix website run build` fails in this shell**
- **Found during:** Task 1
- **Issue:** `npm` is aliased to bun here and `--prefix` makes it look for a script named `website` ("Script not found").
- **Fix:** ran `npm run build` from inside `website/` (AGENTS.md's own wording). It built 10 pages. No code or dependency change.
- **Verification:** `website/dist/features/index.html` and `website/dist/llms.txt` each contain "SFTP" 4 times; the old denial sentences are gone.
- **Committed in:** n/a (command only)

---

**Total deviations:** 1 auto-fixed (1 blocking, environment only).
**Impact on plan:** none. `website/bun.lock` was already untracked and was not staged.

## Issues Encountered

- `testTwoHundredHostsAllParse` from 23-02 already covers 200 hosts without wildcards. The new `testTwoHundredHosts` adds the wildcard patterns and the exact-names assertion under the name the plan asked for, so the two overlap on purpose.
- The 100k test needs about 22 s to create its files and about 45 s to list in a debug build, so it runs only with `SHARK_LARGE_SFTP=1`.

## Known Stubs

None.

## Threat Flags

None. T-23-39 is mitigated by the binary check above, T-23-40 by placeholder-only hosts in the docs (`user@host`, `example.com`) and a fixture that writes only under the throwaway sshd root, and T-23-41 by marking every claim DMG and Homebrew only. No package was installed (T-23-SC).

## Human verification owed (consolidated, plans 23-01 to 23-15)

Not scripted. `bash scripts/run.sh` replaces and re-signs the user's running Shark, and a real server is needed (Remote Login stays off and was never enabled). Check each in light and dark mode.

**Connect and sign-in (23-02, 23-03; SFTP-01)**
1. Connect to Server window: 480 pt wide, 176 pt list with two sections, live filter, single click fills the field, double-click connects, Arrow Down enters the list, Return on a row connects, the password-in-address note appears.
2. Credential sheet for a password server: layout, Return and Esc, focus, VoiceOver, Dock bounce when Shark is not active. Remember in Keychain, then disconnect and reconnect without being asked.
3. Host-key sheet on an unknown host: fingerprint shown, Return and Esc both cancel.
4. The app still launches normally through its launcher with the askpass helper in place.
5. The suggestions show ssh-config hosts and saved servers, filter while typing, and scroll inside their area (SFTP-05).

**Remote pane (23-04, 23-05, 23-06, 23-07)**
6. Connection states in the running app: 44 pt symbol, 150 ms fade, Reduce Motion, 200 ms Connecting delay, status-bar "Reconnecting…" and "Reading folder from the server…", no free-space figure, right to left in Arabic.
7. Remote navigation: the server segment and chevron menu in the path bar, ⌘L with remote paths and addresses, `folder — host` tab and window titles.
8. Gallery and Miller show "Press Space to preview"; Miller hides Created and shows the server folder; a pinned remote tab uses the folder icon.
9. Open in Terminal on a server folder starts there, the "Started in" label reads `user@host:/path`, and Copy ssh Command appears when a terminal already runs (SFTP-02).
10. Server menus (item, empty space, menu bar) show only Open, Open in New Tab, Quick Look, Cut/Copy/Paste, Rename, Copy Path, Open in Terminal and New Folder; the scope menu offers This Folder only; the Inspector shows name, kind, size, modified and permissions; search filters the server folder.

**Transfers, edits, delete, drag (23-08 to 23-12; SFTP-02, SFTP-03, SFTP-04)**
11. Transfers rows (queued, failed with orange triangle, Retry, Dismiss) and the collision sheet's server caption.
12. Delete Permanently: the real alert (warning style, Cancel first and default, red Delete), the menu items with their icon and ⌘⌫, and the New Folder sheet on a live server. Rename also works.
13. In a split pane, drag both ways copies, ⌘-drag moves, and a server file dragged onto a Finder window downloads while the original stays; the drag cursor and every drop site (grid, details, columns, breadcrumb, row) accept server items.
14. Open a remote .txt, edit it in TextEdit and save: the "Uploaded" note appears and the server copy changes. Change the server copy from a terminal and save again: the conflict alert appears. The Not uploaded popover row and status-bar count, and the quit alert (Cancel default, Quit Anyway destructive).
15. Space on a small server file opens Quick Look; a file over 50 MB shows the status-bar note; Esc, Space again or the row's Cancel stops a preview in progress.

**Servers sidebar (23-13; SFTP-05)**
16. Placement and spacing in both sidebar styles; hover, focus ring and eject hover; click, middle-click and ⌘-click open the server; spinner and failed triangle follow the connection.
17. Eject during a large copy shows the alert with Cancel as the default; Disconnect cancels and leaves no partial file.
18. Remove from Servers removes the row and the password is asked for again when re-added. Go › Disconnect from Server enables only on a connected server pane and can be rebound in Settings › Shortcuts. Help › Shark Help shows the server rows.

**Localization and docs (23-14, 23-15)**
19. Page through a transfer title, the status bar `n not uploaded` and the quit alert with the app language set to Arabic, German and Japanese, and read the wording as a native speaker would.
20. `cd website && npm run dev`, then the Features page Servers group at about 1280 px and about 390 px wide.
21. 23-01 coverage: remote locations are never recorded in Recent Folders or Recents (the guard exists, no test asserts it).
22. Optional: time the 100,000-entry listing against a release build; the debug-build figure above is 45 s.

## Next Phase Readiness

Phase 23 has all 15 plans summarized. Still owed to release tagging, not done here by design: bump the version, set `WhatsNew.release`, rewrite `WhatsNew.pages`, `alsoNew` and `fixed` (with mocks and 8-language strings), and move `[Unreleased]` under the version heading. REQUIREMENTS.md SFTP-01..05 are left for the orchestrator. The orchestrator should run phase verification and the human items above before the 1.1.0 tag.

## Self-Check: PASSED

- Files exist: `website/src/data/features.ts`, `website/src/pages/llms.txt.ts`, `PRODUCT.md`, `CHANGELOG.md`, `DESIGN.md`, both test files.
- Commits `63ed551`, `7f4c76e` and `6026a5d` are ancestors of HEAD.
- `swift build`, `swift build --disable-default-traits`, `swift test` (550 XCTest with 5 skipped, 76 swift-testing, 0 failures) and `swift test --disable-default-traits` (389 XCTest with 4 skipped, 0 failures) pass; `SHARK_LARGE_SFTP=1` run of `testLargeFolderListing` plus `SSHConfigHostsTests` passes (7 tests).

---
*Phase: 23-network-connections-sftp*
*Completed: 2026-12-04*
