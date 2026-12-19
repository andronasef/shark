---
gsd_state_version: "1.0"
milestone: v2.1
milestone_name: Everyday Mac Workflows
current_phase: 23
current_phase_name: "Network Connections: SFTP"
status: verifying
stopped_at: Completed 23-15-PLAN.md
last_updated: "2026-12-04T10:54:56.578Z"
last_activity: 2026-12-04
last_activity_desc: Phase 23 execution started
state_head: 2d3ad8d3bdc193af50c6fc00cd41a087c8751ea2
progress:
  total_phases: 12
  completed_phases: 8
  total_plans: 16
  completed_plans: 16
  percent: 67
---

# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-11-06)

**Core value:** Native Finder familiarity with safe, fast daily file work reachable by mouse and keyboard.
**Current focus:** Phase 23 — Network Connections: SFTP

## Current Position

Phase: 23 (Network Connections: SFTP) — EXECUTING
Plan: 15 of 15
Status: Phase complete — ready for verification
Last activity: 2026-12-04 — Phase 23 execution started

Progress: [███████░░░] 67% (0/20 phases complete)

## Accumulated Context

- Latest authority: user requested gsd-autonomous implementation of all three groups on 2026-11-06. Group 3 is in scope; choose reasonable native defaults instead of reopening agreed questions.
- Execution scope: EVERYDAY-MAC-MILESTONE.md; root ROADMAP.md explains decisions; REQUIREMENTS.md maps all 47 requirements exactly once.
- Phase structure changed 2026-11-29: original 17 and 20–31 consolidated into Phases 20, 21, 22 (see ROADMAP). Phases 12–16, 18, 19 are done; 17 is merged into 20. Audit/complete/cleanup only after genuine verification; no public version bump, tag, deployment or release requested.
- Baselines reported by parent 2026-11-06: swift test passed after clearing stale .build cache; website npm run build passed (10 pages). No source/dependency/toolchain changes were needed. cua-driver 0.37.0 daemon is healthy for native QA.
- Preserve unrelated untracked .claude/. Volume eject already committed as a19a03d.
- Phase research should validate public APIs, actual archive format support, iCloud metadata/account limits and real Services behavior. No new project-wide research was needed for milestone setup.
- Previous milestone verification/invariants below are retained as historical records, not fresh verification for v2.1. Prior snapshots and phase artifacts are preserved in milestones/v2.0-*.
- Design authority: PRODUCT.md (standing preference: Finder look), DESIGN.md, and .impeccable/surfaces/sources-shark-views-contentview-swift.md.
- Build & run: `scripts/run.sh` builds, copies into Shark.app and relaunches. Tests: `swift test`.
- Verification: 68 unit tests passing with 0 failures; live native test verified via cua-driver.
- Invariants verified:
  - Pro tab strip with reordering, pinning, locking, coloring, session restore across restarts.
  - Explorer clipboard operations (Cut/Copy/Paste) with cut item dimming, symmetric Undo/Redo stack.
  - Inline rename with stem pre-selection excluding extension.
  - Rich status bar and bottom path bar.
  - Cascading subfolder menus from breadcrumbs and bottom path bar with recursive nesting.
  - Hover quick-previews for images and text files.
  - Saved tab groups persistence and restoration.
  - Drag-and-drop moves by default and copies only when Alt/Option is held.
  - ⌘K Command Palette fuzzy searching actions, places, and tab groups with keyboard execution.
  - Comprehensive native menu bar (File, Edit, View, Tab, Go, Window, Help) with standard macOS shortcuts.
  - Real Miller Columns view (⌘3) cascading horizontally with keyboard navigation (←/→/↑/↓) and leaf file preview pane.
  - Polished empty, loading, and permission-denied feedback states with Full Disk Access direct link.
  - Liquid glass translucency across window backdrop, tab strip, sidebar, and floating modals.

### Quick Tasks Completed

| # | Description | Date | Commit | Directory |
|---|-------------|------|--------|-----------|
| 261021-x6a | Add update-alert checker for DMG, Homebrew and App Store installs | 2026-10-22 | 48e1df2 | [261021-x6a-add-update-alert-checker-for-dmg-homebre](./quick/261021-x6a-add-update-alert-checker-for-dmg-homebre/) |
| 261219-n0j | Read Default View Mode and show-hidden settings for new tabs/panes | 2026-12-19 | 8876c8b | .planning/quick/261219-n0j-fix-views-read-the-default-view-mode-and-show-hidden-files-s |
| 261219-n0k | Remember view settings per folder | 2026-12-19 | 83296b1 | .planning/quick/261219-n0k-feat-views-remember-view-settings-per-folder-view-mode-sort |
| 261219-n0l | Drag-to-reorder tabs + Move Tab Left/Right | 2026-12-19 | d1acde8 | .planning/quick/261219-n0l-fix-tabs-make-drag-to-reorder-tabs-work-tabitemview-swift-13 |
| 261219-n0m | Calculate Size progress window with Cancel | 2026-12-19 | ee731e1 | .planning/quick/261219-n0m-fix-size-give-calculate-size-visible-feedback-progress-cance |
| 261219-n0n | SFTP issue #1 follow-ups | 2026-12-19 | 299f389 | .planning/quick/261219-n0n-fix-sftp-github-issue-1-follow-ups-controlpersist-10m-to-1h |
| 261219-n0o | Sidebar macOS 27 click/hover offset (#6) | 2026-12-19 | 32faeac | .planning/quick/261219-n0o-fix-sidebar-github-issue-6-macos-27-click-hover-one-row-offs |

## Blockers/Concerns

None at initialization. Human system privacy prompts, iCloud account states, network servers, installed Services and AirDrop peers may limit live validation; record exact limits rather than fabricate completion.

## Session Continuity

**Last session:** 2026-12-04T10:54:56.353Z
**Stopped at:** Completed 23-15-PLAN.md
**Resume file:** None

Resume with gsd-autonomous at Phase 12. The task is all three groups, not planning alone. Preserve phase context/plans/summaries/verification and update this state after each phase.

## Performance Metrics

| Plan | Duration | Tasks | Files |
|------|----------|-------|-------|
| Phase 23 P01 | 30 min | 3 tasks | 18 files |
| Phase 23 P02 | 15 min | 3 tasks | 19 files |
| Phase 23 P03 | 50 min | 3 tasks | 21 files |
| Phase 23 P04 | 16min | 3 tasks | 18 files |
| Phase 23 P05 | 12min | 3 tasks | 23 files |
| Phase 23 P06 | 15 min | 2 tasks | 25 files |
| Phase 23 P07 | 25 min | 3 tasks | 12 files |
| Phase 23 P08 | 25min | 3 tasks | 19 files |
| Phase 23 P09 | 8 min | 3 tasks | 16 files |
| Phase 23 P10 | 15 min | 3 tasks | 23 files |
| Phase 23 P11 | 9 min | 3 tasks | 17 files |
| Phase 23 P12 | 14 min | 2 tasks | 11 files |
| Phase 23 P13 | 40 min | 3 tasks | 21 files |
| Phase 23 P14 | 11 min | 2 tasks | 17 files |
| Phase 23 P15 | 15 min | 3 tasks | 7 files |

## Decisions

- [Phase 23]: SFTP batch quoting: double quotes with only backslash and double quote escaped; glob characters are never escaped (sftp treats quoted args literally, A2 probe)
- [Phase 23]: isDirectory for remote symlinks compares pwd before and after a best-effort -cd
- [Phase 23]: Suggestion rows filter on title or address so a click that fills the field keeps the row (double-click connects)
- [Phase 23]: Return on a highlighted suggestion is handled in connect() by copying the selected row first
- [Phase 23]: 23-03: Launcher @main calls SharkApp.main(); askpass helper is Shark's own binary, no second target
- [Phase 23]: 23-03: after a cancelled prompt the rest of that ssh attempt is cancelled without a sheet (ssh retries passwords 3 times on non-zero exit)
- [Phase 23]: 23-03: askpass server trusts the registered attempt and server, never the helper claim; Keychain write only after a successful connect, codes never stored
- [Phase 23]: 23-04: Host Key Changed offers Copy Command and Try Again but no Reconnect; the ssh-keygen -R command is built from the server and shell quoted, never from ssh text
- [Phase 23]: 23-04: RemoteFailure and NavigationState.isRemote are declared outside #if Sparkle because @Observable does not instrument properties inside #if
- [Phase 23]: 23-05: Cmd+L text that looks like user@host:/path but fails SFTPAddress validation is refused, never read as a relative path; control characters are refused before trimming
- [Phase 23]: Open in Terminal on a server folder connects through SFTPConnections.ensureConnected (not SFTPService directly) so the sidebar state and sign-in sheets stay accurate; the terminal runs /usr/bin/ssh -t over the master with no BatchMode.
- [Phase 23]: Remote shell command is cd <shellQuoted path>; exec $SHELL -l. The drawer toggled on a remote pane starts a local shell in the home folder (reversible, one branch in ContentView.prepareTerminal).
- [Phase 23]: Hover preview is gated once in HoverPreviewService.supportsPreview (isFileURL); remote panes stop FSEvents and skip DiskSpaceService in the folder task.
- [Phase 23]: Search scope is pinned to This Folder in searchScope.didSet and currentURL.didSet, so every navigation path is covered
- [Phase 23]: Leaving a server clears the typed filter so it does not start a local Spotlight search
- [Phase 23]: Remote item menu is a separate remoteContextMenu; empty-space menu is gated inline
- [Phase 23]: 23-08: Replace on a server deletes permanently (sheet says so); Replace on the Mac trashes and restores on failure; remote transfers record no undo
- [Phase 23]: Remote rename checks the exact new name against a fresh listing (OpenSSH rename can overwrite); Delete Permanently… reuses the moveToTrash shortcut slot; server edits record no Undo
- [Phase 23]: Drop mode lives in FileDragSelection.dropMode: Mac and server copy, inside one server move, option copies, command moves
- [Phase 23]: A server drag outside the app offers copy only; in-app server items travel as org.shark.remote-item and are accepted only for known servers
- [Phase 23]: RemoteFilePromiseProvider needs a convenience init because NSFilePromiseProvider calls init() on the subclass
- [Phase 23]: A copy holding an edit the server lacks (Keep Server Copy or Not uploaded) is reopened as it is, never refetched, so no edit is destroyed.
- [Phase 23]: Pending edit uploads retry when SFTPConnections enters connected from a non-connected state or after a real reconnect.
- [Phase 23]: 23-12: Space during a preview download cancels it (local or remote); remote previews open the panel only once the copy is ready
- [Phase 23]: 23-13: Disconnect asks only while transfers run (Cancel default) and awaits cancelAll before closing so partial files are cleaned; Remove from Servers always deletes Keychain secrets, no confirmation
- [Phase 23]: 23-13: Go > Disconnect from Server has no default shortcut and lives inside #if Sparkle with its Help bindings
- [Phase 23]: 23-14: plural count strings live only in the .stringsdict (removed from .strings); testSourceKeysAreInCatalog guards shown literals
- [Phase 23]: 23-15: Features page and CHANGELOG claim SFTP as DMG and Homebrew only; WhatsNew, version bump and tag stay with the release step
- [Phase 23]: 23-15: 100k-entry server listing passes (45 s debug, parse 2 s); large backstop is env-gated by SHARK_LARGE_SFTP=1
