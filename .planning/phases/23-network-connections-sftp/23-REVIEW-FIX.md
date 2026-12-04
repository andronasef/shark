---
phase: 23
fixed_at: 2026-12-04T11:36:53Z
review_path: .planning/phases/23-network-connections-sftp/23-REVIEW.md
iteration: 1
findings_in_scope: 16
fixed: 15
skipped: 1
status: partial
---

# Phase 23: Code Review Fix Report

**Fixed at:** 2026-12-04T11:36:53Z
**Source review:** .planning/phases/23-network-connections-sftp/23-REVIEW.md
**Iteration:** 1

**Summary:**
- Findings in scope: 16 (CR-01, CR-02, WR-01 … WR-14; Info findings left alone)
- Fixed: 15
- Skipped: 1 (WR-10, not a bug)

**Verification:** ran in the main checkout on `main`, not in a worktree. `swift build` and `swift build --disable-default-traits` both compile. `swift test` ran 569 XCTest tests with 0 failures and 5 skipped (4 opt-in performance tests and the opt-in large-listing test). The Swift Testing run passed 76 tests in 21 suites. The SFTP tests run against the ThrowawaySSHD fixture.

## Fixed Issues

### CR-01: Replace on a server deletes the existing item before the upload, so a failed or cancelled upload loses both copies
**Files modified:** `Sources/Shark/Services/SFTP/SFTPTransfers.swift`, `Tests/SharkTests/SFTPTransferTests.swift`
**Commit:** 7309dc3
**Status:** fixed: requires human verification
**Applied fix:** Uploads and relays now go to a hidden `.XXXXXXXX.shark-partial` sibling and are renamed into place with posix-rename only once complete. A Replace keeps the existing item until then; a folder, or a change of kind, is removed only after the new item has fully arrived. Tests: `testStoppedReplaceKeepsTheServerItem` and `testReplaceAcrossKinds`.

### CR-02: Saving an edit truncates the server file in place; a failed upload plus the conflict default plus the quit check loses the user's edit
**Files modified:** `Sources/Shark/Services/SFTP/RemoteEditCache.swift`, `SFTPService.swift`, `SFTPLocation.swift`, `SFTPTransfers.swift`, `Tests/SharkTests/RemoteEditTests.swift`
**Commit:** b159964
**Status:** fixed: requires human verification
**Applied fix:**
- A saved edit is uploaded with the new `SFTPService.replaceFile` (temp sibling, then rename), so the server file is never left partial. Because a stopped save leaves the server unchanged, Retry no longer raises a false conflict.
- A file opened through a server symlink is still written through the link.
- The quit count now also includes edits waiting out the 400 ms debounce and edits kept by Keep Server Copy.
- `clear()` still deletes the copies after an explicit Quit Anyway, as the conflict alert already says ("stays on this Mac until you quit"). Nothing is moved to Application Support.
- Tests: `testStoppedSaveKeepsTheServerFileAndRetriesWithoutAConflict`, `testSavingThroughALinkKeepsTheLink`, and the Keep Server Copy count in `testConflictKeepAndOverwrite`.

### WR-01: Accepted askpass sockets inherit O_NONBLOCK, so the first read can return EAGAIN and cancel the prompt
**Files modified:** `Sources/Shark/Services/SFTP/Askpass/AskpassIPC.swift`, `Tests/SharkTests/AskpassIntegrationTests.swift`
**Commit:** cd544fe
**Applied fix:** `serve()` clears O_NONBLOCK on the accepted socket. Test: `testSlowWriterIsAnswered`.

### WR-02: Broker waiters can be stranded forever, which hangs ssh
**Files modified:** `Sources/Shark/Services/SFTP/Askpass/AskpassBroker.swift`, `Tests/SharkTests/AskpassBrokerTests.swift`
**Commit:** 541c7a0
**Status:** fixed: requires human verification
**Applied fix:** A waiter whose attempt has already ended passes the turn to the next waiter before it cancels. Test: `testEndedWaiterPassesTheTurnOn`.

### WR-03: External `sftp://` URL drags bypass the T-23-30 known-server check; the file-URL fallback turns them into local moves
**Files modified:** `Sources/Shark/Services/SFTP/SFTPLocation.swift`, `Sources/Shark/Views/Directory/RemoteDrag.swift`, `Tests/SharkTests/SFTPLocationTests.swift`
**Commit:** e9db59f
**Applied fix:**
- Both drop importers route through `DroppedURL.accepting`, which requires a parseable location on a known server.
- `SFTPLocation(url:)` validates the host and user.
- `url` never falls back to a file URL.
- Relative paths are anchored at "/".
- The reviewer's example user "a b" was already encoded safely; the IPv6 and relative-path cases were real.

### WR-04: Quit ignores running uploads and moves, cannot clean up cancelled downloads, and leaves ControlMasters running
**Files modified:** `Sources/Shark/SharkApp.swift`, `SFTPConnections.swift`, `SFTPTransfers.swift`, `RemoteEditCache.swift`, `TransferStatusView.swift`, 8 × `Localizable.strings` / `.stringsdict`, `CHANGELOG.md`, tests
**Commit:** afa8ab3
**Status:** fixed: requires human verification
**Applied fix:**
- The quit alert now also warns about running and queued transfers, with a new plural-aware string in all 8 languages.
- Quit returns `.terminateLater` and calls the new `SFTPConnections.shutDown()`. That cancels every job and waits for its cleanup, sends `ssh -O exit` to each master, removes the control and askpass sockets, then replies.
- Finished rows lingering on screen are no longer counted as running.
- `cancelDownloads()` had no callers left and was removed.
- Tests: `testShutDownStopsTransfersAndClosesTheMaster` and `testQuitPromptNamesRunningTransfers`.
- The quit flow itself was not exercised in the running app.

### WR-05: `fulfilPromise` deletes or overwrites a destination that may have existed before
**Files modified:** `Sources/Shark/Services/SFTP/SFTPTransfers.swift`, `Tests/SharkTests/SFTPTransferTests.swift`
**Commit:** b6821be
**Applied fix:** An existing destination is refused up front, so anything removed on failure was written by Shark. All current callers already pass fresh paths. Test: `testPromiseNeverTouchesAnExistingDestination`.

### WR-06: Cancelled or failed relay uploads, and folder uploads, leave partial items on the target server
**Files modified:** `Sources/Shark/Services/SFTP/SFTPTransfers.swift`, `Tests/SharkTests/SFTPTransferTests.swift`
**Commit:** 7309dc3 (same change as CR-01); 743786e (follow-up)
**Applied fix:**
- Every upload and relay, folders included, lands under the hidden temp name. On failure or Stop, a detached cleanup removes it. Test: `testStoppedFolderUploadLeavesNothing`.
- Follow-up 743786e: `testDisconnectCancelsTransfers` now looks for the hidden partial. The new timing also exposed an older race: a pane listing that a user Disconnect cut short overwrote "Disconnected" with "connection lost". `noteDropped` now ignores a user disconnect.

### WR-07: Action popover New File and Duplicate run against the local disk on a remote pane
**Files modified:** `Sources/Shark/Services/FileOperationsService.swift`, `Sources/Shark/ContentView.swift`, `Tests/SharkTests/FileOperationsTests.swift`
**Commit:** e4fd34c
**Applied fix:** The popover hides both actions on server panes. `createFile` and `copy` also refuse non-file URLs. Test: `testServerURLsNeverReachTheLocalDisk`.

### WR-08: Port 22 and no port are treated as different servers
**Files modified:** `Sources/Shark/Services/SFTP/SFTPLocation.swift`, tests
**Commit:** 48118b4
**Applied fix:** `SFTPServer` equality and hashing use `effectivePort`. Keychain labels already used `effectivePort`. Test: `testPort22AndNoPortAreTheSameServer`.

### WR-09: Keychain `deleteAll` removes passphrases that belong to other servers
**Files modified:** `Sources/Shark/Services/SFTP/Askpass/AskpassClassifier.swift`, `KeychainStore.swift`, tests
**Commit:** bf312ce
**Applied fix:** A passphrase account is parsed back to its whole server label, and `deleteAll` matches that label exactly. Test: `testPassphraseAccountsMatchTheirWholeServer`, which is pure and never touches the keychain.

### WR-11: The `rename` doc says it never replaces, but OpenSSH uses posix-rename, which does
**Files modified:** `Sources/Shark/Services/SFTP/SFTPService.swift`, `Sources/Shark/State/NavigationState.swift`, `RemoteFailure.swift`, tests
**Commit:** 9a1707c
**Status:** fixed: requires human verification
**Applied fix:** `rename(_:to:replacing:)` checks for a taken name right before the rename unless `replacing` is set. The doc comment is corrected and names the remaining small window between the check and the rename. Test: `testServiceRenameNeverReplacesUnlessAsked`.

### WR-12: Quick Look's 50 MB limit is checked on the symlink entry, not its target
**Files modified:** `Sources/Shark/Services/SFTP/SFTPService.swift`, `Sources/Shark/Services/QuickLookCoordinator.swift`, tests
**Commit:** ae7a91b
**Applied fix:** A link is resolved with the new `linkTarget`, and the size decision uses the target's entry. Test: `testPrepareRemoteJudgesLinksByTheirTarget`.

### WR-13: ⌘⌫ in a rename or filter field on a remote pane opens Delete Permanently instead of editing text
**Files modified:** `Sources/Shark/SharkApp.swift`
**Commit:** 0fb2e2b
**Applied fix:** The remote Delete Permanently command first forwards `deleteToBeginningOfLine:` to a focused text editor, as the local Move to Trash command does. This one-line UI change has no unit test and was not checked in the running app.

### WR-14: Concurrent opens of one remote file race on the shared `.fetching` staging path, and a save made during a fetch is overwritten
**Files modified:** `Sources/Shark/Services/SFTP/RemoteEditCache.swift`, `Tests/SharkTests/RemoteEditTests.swift`
**Commit:** 6755c80
**Status:** fixed: requires human verification
**Applied fix:**
- A second open waits for the entry's running fetch instead of starting another.
- The fetched bytes replace the copy only if the copy is unchanged since the fetch started and matches the last synced state. Otherwise the save is kept and uploads as usual.
- Tests: `testOpeningTwiceAtOnceSharesOneFetch` and `testASaveDuringARefetchIsKept`. The second test caught a save that was uploaded during the fetch, which the reviewer's `synced`-only check would have missed.

## Skipped Issues

### WR-10: Backslash escaping is wrong for non-glob sftp commands
**File:** `Sources/Shark/Services/SFTP/SFTPService.swift` (`SFTPBatch.quote`)
**Reason:** Not a bug. OpenSSH sftp's `makeargv` unescapes `\\` to `\` for every command, not only glob commands. I probed rename, mkdir, rm, put and get against ThrowawaySSHD, and all handle backslash names correctly with the current quoting. Commit 0f7686e adds a regression test (`testQuotingAndGlobNames`) that covers rename, mkdir, rm and rmdir of backslash names.
**Original issue:** Paths are escaped with `\\` for every command, but the reviewer believed only glob-expanding commands unescape it.

---

_Fixed: 2026-12-04T11:36:53Z_
_Fixer: Claude (gsd-code-fixer)_
_Iteration: 1_
