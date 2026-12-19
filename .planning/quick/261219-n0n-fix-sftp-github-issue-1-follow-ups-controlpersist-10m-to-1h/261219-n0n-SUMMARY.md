---
phase: quick-261219-n0n
plan: 01
subsystem: sftp
tags: [sftp, ssh, sidebar, controlpersist]
status: complete
commits: 1
plan_head_before: ee731e1
plan_head_after: 299f389
key-files:
  modified:
    - Sources/Shark/Services/SFTP/SFTPService.swift
    - Sources/Shark/Services/SFTP/SFTPConnections.swift
    - Sources/Shark/Services/SFTP/SavedServers.swift
    - Sources/Shark/State/WorkspaceState.swift
    - Sources/Shark/Views/Sidebar/ServersSidebarSection.swift
    - Sources/Shark/Views/Sidebar/PlacesSidebarView.swift
    - Sources/Shark/Views/Navigation/ConnectToServerView.swift
    - Sources/Shark/Views/Directory/DirectoryView.swift
commit: 299f389
---

# Quick 261219-n0n: SFTP GitHub issue #1 follow-ups

One commit, `299f389 fix(sftp): save each server folder, stay connected an hour, open in the split pane`.

## What changed

- **ControlPersist 1h.** The master argv moved into `SFTPService.masterArguments(server:controlPath:extraOptions:)`. `SFTPService` tracks `masters` and has `disconnectAll()`. `SFTPConnections.shutDown()` calls it, so a master started by a bare batch is closed on quit too. A master found alive in the service's own control folder is also added to `masters`.
- **One Servers row per folder.** `SavedServer.id` is now `SFTPLocation`. The stored JSON shape is unchanged, so 1.1.0 data loads as before. `remember` dedupes per normalized folder and moves the entry to the top. `remove(_ entry:)` removes one folder. Labels read `folder — host` when a server has several folders (the home row keeps the host). `rowID` and the inside-dot are per folder. `forget(entry)` deletes Keychain secrets only with the server's last row.
- **Split pane.** `WorkspaceState.openServer` goes through `open(_:from:newTab: false)` when the active tab is split. Otherwise it opens a new tab. A locked tab still gets a new tab through `open`.
- **Add to Sidebar.** Added to a single server folder's context menu and to a server pane's background menu. Both are inside `#if Sparkle` and use `SFTPLocation(url:)`, so no password can be saved. The string is in all 8 catalogs.
- Docs: CHANGELOG (one User Changelog bullet, now 4 of max 5, plus Added, Changed and Fixed entries), `website/src/data/features.ts` (`sftp-browse`, `sftp-sidebar`) and DESIGN.md section 9. `MouseHelp.zones` is untouched because no mouse binding changed.

## Tests

New or updated tests:
- `SavedServersTests`: per-folder entries, the same folder with a trailing slash or port 22, 1.1.0 JSON compatibility, remove one folder, no password in the stored data.
- `ServersSidebarTests`: labels, row ids, per-folder inside, secrets kept until the last row.
- `WorkspaceStateTests`: split and non-split `openServer`.
- `SFTPLocationTests`: `masterArguments` has exactly one `ControlPersist=1h`.
- `SFTPIntegrationTests`: `disconnectAll` closes a master that a batch started on its own.

## Verification (real results)

- `swift test` (full): 587 tests, 0 failures, 5 skipped (environment-gated, e.g. `SHARK_LARGE_SFTP`).
- The filtered run of SavedServers, ServersSidebar, WorkspaceState, SFTPLocation, Localization and SFTPIntegration tests had 84 tests, 0 failures. The integration tests ran against the local throwaway sshd.
- `swift build --disable-default-traits --scratch-path .build-appstore` (App Store variant): Build complete.
- All 8 catalogs contain `"Add to Sidebar"` exactly once.
- `features.ts` imports under node strip-types and prints 10 groups.

## Not verified

- The live UI was not checked: no `scripts/run.sh` launch, no manual two-folder, split-pane or Add to Sidebar run, and no `pgrep 'ssh -fNM'` check after quit. The master-close behavior is covered only by the integration test against the local sshd.
- `website/node_modules` is absent (metered connection, not installed), so `npm run build` and the desktop and mobile layout check of the features page were not run. Only the data file was checked.

## Deviations from Plan

**1. [Rule 1 - Bug] features.ts apostrophe.** My first features.ts edit put an unescaped apostrophe inside a single-quoted string. The node import caught it and I reworded the sentence before committing. No other deviations.

The plan's pre-commit protected-branch assertion would refuse `main`. The batch dispatch explicitly runs on the primary checkout in sequential mode, so the commit went on `main`, as the earlier batch items did.

## Deferred / out of scope

- `.planning/state.json` was already modified before this work and was left uncommitted. Nothing else was left untracked by this change.

## Known Stubs

None.

## Threat Flags

None. No new network endpoints or trust boundaries beyond the plan's threat model.

## Self-Check: PASSED

Commit 299f389 exists on `main` and contains 24 files, all from the plan's `files_modified`. The SUMMARY itself is not committed, as instructed.
