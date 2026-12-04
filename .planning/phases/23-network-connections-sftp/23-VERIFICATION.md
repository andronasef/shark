---
phase: 23-network-connections-sftp
verified: 2026-12-04T13:00:00Z
status: human_needed
score: 6/11 must-haves verified
covered_files:
  - ".planning/phases/23-network-connections-sftp/23-01-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-01-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-02-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-02-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-03-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-03-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-04-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-04-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-05-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-05-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-06-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-06-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-07-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-07-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-08-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-08-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-09-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-09-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-10-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-10-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-11-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-11-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-12-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-12-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-13-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-13-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-14-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-14-SUMMARY.md"
  - ".planning/phases/23-network-connections-sftp/23-15-PLAN.md"
  - ".planning/phases/23-network-connections-sftp/23-15-SUMMARY.md"
  - "CHANGELOG.md"
  - "DESIGN.md"
  - "PRODUCT.md"
  - "Sources/Shark/Launcher.swift"
  - "Sources/Shark/Models/FileItem.swift"
  - "Sources/Shark/Models/FileMetadata.swift"
  - "Sources/Shark/Services/CollisionTransfer.swift"
  - "Sources/Shark/Services/CommandPaletteService.swift"
  - "Sources/Shark/Services/FileClipboardService.swift"
  - "Sources/Shark/Services/FileDragSelection.swift"
  - "Sources/Shark/Services/FileOperationsService.swift"
  - "Sources/Shark/Services/HoverPreviewService.swift"
  - "Sources/Shark/Services/MetadataExtractor.swift"
  - "Sources/Shark/Services/ProcessRunner.swift"
  - "Sources/Shark/Services/QuickLookCoordinator.swift"
  - "Sources/Shark/Services/RecentItems.swift"
  - "Sources/Shark/Services/SFTP/Askpass/AskpassBroker.swift"
  - "Sources/Shark/Services/SFTP/Askpass/AskpassClassifier.swift"
  - "Sources/Shark/Services/SFTP/Askpass/AskpassIPC.swift"
  - "Sources/Shark/Services/SFTP/KeychainStore.swift"
  - "Sources/Shark/Services/SFTP/LsParser.swift"
  - "Sources/Shark/Services/SFTP/RemoteEditCache.swift"
  - "Sources/Shark/Services/SFTP/RemoteFailure.swift"
  - "Sources/Shark/Services/SFTP/SFTPConnections.swift"
  - "Sources/Shark/Services/SFTP/SFTPLocation.swift"
  - "Sources/Shark/Services/SFTP/SFTPService.swift"
  - "Sources/Shark/Services/SFTP/SFTPTransfers.swift"
  - "Sources/Shark/Services/SFTP/SSHConfigHosts.swift"
  - "Sources/Shark/Services/SFTP/SavedServers.swift"
  - "Sources/Shark/Services/ShortcutStore.swift"
  - "Sources/Shark/Services/SubfolderMenuBuilder.swift"
  - "Sources/Shark/Services/URL+AncestorChain.swift"
  - "Sources/Shark/SharkApp.swift"
  - "Sources/Shark/State/NavigationState.swift"
  - "Sources/Shark/State/WorkspaceSnapshot.swift"
  - "Sources/Shark/State/WorkspaceState.swift"
  - "Sources/Shark/State/WorkspaceTab.swift"
  - "Sources/Shark/Terminal/PTYSession.swift"
  - "Sources/Shark/Terminal/TerminalDrawerContainerView.swift"
  - "Sources/Shark/Terminal/TerminalMenuItems.swift"
  - "Sources/Shark/Views/ContentView.swift"
  - "Sources/Shark/Views/Directory/DetailsTableView.swift"
  - "Sources/Shark/Views/Directory/DirectoryStateViews.swift"
  - "Sources/Shark/Views/Directory/DirectoryView.swift"
  - "Sources/Shark/Views/Directory/FileDragSource.swift"
  - "Sources/Shark/Views/Directory/IconsGridView.swift"
  - "Sources/Shark/Views/Directory/MillerColumnsView.swift"
  - "Sources/Shark/Views/Directory/RemoteConnectionStateView.swift"
  - "Sources/Shark/Views/Directory/RemoteDrag.swift"
  - "Sources/Shark/Views/Directory/TransferStatusView.swift"
  - "Sources/Shark/Views/Help/HelpView.swift"
  - "Sources/Shark/Views/Inspector/InspectorPanelView.swift"
  - "Sources/Shark/Views/Navigation/AskpassSheets.swift"
  - "Sources/Shark/Views/Navigation/BottomPathBarView.swift"
  - "Sources/Shark/Views/Navigation/BreadcrumbBarView.swift"
  - "Sources/Shark/Views/Navigation/ConnectToServerView.swift"
  - "Sources/Shark/Views/Navigation/FinderChromeView.swift"
  - "Sources/Shark/Views/Operations/CollisionSheet.swift"
  - "Sources/Shark/Views/Operations/NewItemSheet.swift"
  - "Sources/Shark/Views/Sidebar/PlacesSidebarView.swift"
  - "Sources/Shark/Views/Sidebar/ServersSidebarSection.swift"
  - "Sources/Shark/Views/Workspace/DualPaneContainerView.swift"
  - "Sources/Shark/Views/Workspace/TabItemView.swift"
  - "Tests/SharkTests/AncestorChainTests.swift"
  - "Tests/SharkTests/AskpassBrokerTests.swift"
  - "Tests/SharkTests/AskpassClassifierTests.swift"
  - "Tests/SharkTests/AskpassIntegrationTests.swift"
  - "Tests/SharkTests/CollisionTransferTests.swift"
  - "Tests/SharkTests/CommandPaletteAndKeyboardTests.swift"
  - "Tests/SharkTests/FileDragSelectionTests.swift"
  - "Tests/SharkTests/FileOperationsTests.swift"
  - "Tests/SharkTests/HoverPreviewTests.swift"
  - "Tests/SharkTests/LocalizationTests.swift"
  - "Tests/SharkTests/LsParserTests.swift"
  - "Tests/SharkTests/NavigationStateTests.swift"
  - "Tests/SharkTests/ProcessRunnerTests.swift"
  - "Tests/SharkTests/RecentItemsTests.swift"
  - "Tests/SharkTests/RemoteEditTests.swift"
  - "Tests/SharkTests/RemoteFailureTests.swift"
  - "Tests/SharkTests/SFTPIntegrationTests.swift"
  - "Tests/SharkTests/SFTPLocationTests.swift"
  - "Tests/SharkTests/SFTPTransferTests.swift"
  - "Tests/SharkTests/SSHConfigHostsTests.swift"
  - "Tests/SharkTests/SavedServersTests.swift"
  - "Tests/SharkTests/ServersSidebarTests.swift"
  - "Tests/SharkTests/SessionStoreTests.swift"
  - "Tests/SharkTests/ShortcutStoreTests.swift"
  - "Tests/SharkTests/TerminalOpeningTests.swift"
  - "Tests/SharkTests/ThrowawaySSHD.swift"
  - "website/src/data/features.ts"
  - "website/src/pages/llms.txt.ts"
covered_digest: "v4:sha256:0e54a5c5616d12226ec902a509896f1b8dc5c469909c9e019a39f81d79b614a7"
behavior_unverified: 5
overrides_applied: 0
behavior_unverified_items:
  - truth: "Credential, host-key, conflict, delete and quit prompts appear as native sheets and alerts with the specified focus, default button and Esc behaviour"
    test: "Connect to a password server, an unknown-host server and a changed-host-key server; trigger Delete Permanently, an edit conflict and Quit with an upload pending"
    expected: "Secure-field sheet, fingerprint sheet (Return and Esc both cancel), delete alert (Cancel default), conflict alert (Keep Server Copy default), quit alert (Cancel default). Nothing loops."
    why_human: "Broker, classifier and decision logic have unit and askpass-integration tests. Sheet layout, focus, Dock bounce and runModal behaviour need a running app and a live server."
  - truth: "Dragging server items out to Finder or another app downloads them on drop and never removes them from the server; drag cursor and every drop site accept server items"
    test: "In a split pane drag both ways (copy, Cmd-drag move), then drag a server file onto a Finder window"
    expected: "Copy by default, move with Cmd, file arrives in Finder, original stays on the server, Downloading row shows."
    why_human: "fulfilPromise and the drop path are tested (testPromise*, testDrop*). A real NSFilePromiseProvider drag session cannot be driven from XCTest."
  - truth: "Space on a server file opens the Quick Look panel on the cached copy; Esc, Space again or the row's Cancel stops a preview"
    test: "Space on a small server file, a file over 50 MB, then Esc during a download"
    expected: "Panel opens; over 50 MB shows the status-bar note; Esc cancels the download."
    why_human: "Size decision and cancel are tested (testPrepareRemote*, testEscCancelsAPreviewDownload). The QLPreviewPanel itself is a running-app behaviour."
  - truth: "The Servers sidebar section behaves as specified: click, middle-click and Cmd-click open; eject disconnects (asking only while transfers run); Remove forgets the entry and its Keychain secrets"
    test: "Save a server, then exercise each row gesture and the context menu; eject during a large copy"
    expected: "Row states follow the connection; eject alert has Cancel default; Disconnect leaves no partial file."
    why_human: "State and cancellation are tested (testDisconnectCancelsTransfers). Hover, focus ring, spacing and gestures are visual and interactive."
  - truth: "Quit with running transfers or unsent edits warns, stops the jobs, closes every ControlMaster and then quits (terminateLater flow)"
    test: "Start a large upload, press Cmd-Q, choose Quit Anyway; repeat with Cancel"
    expected: "Alert names the counts; app exits cleanly; no ssh master process remains; no half-written server file."
    why_human: "SFTPConnections.shutDown is tested (testShutDownStopsTransfersAndClosesTheMaster). The NSApplication terminateLater reply path was not exercised in the running app (23-REVIEW-FIX, WR-04)."
human_verification:
  - test: "Connect and sign-in (23-15-SUMMARY items 1-5)"
    expected: "Connect to Server window layout and suggestions; credential sheet incl. Remember in Keychain round trip; host-key sheet; app still launches normally with the askpass helper in place."
    why_human: "Sheets, focus, VoiceOver, Dock bounce and a real server with a password are needed."
  - test: "Remote pane states and navigation (items 6-10)"
    expected: "Connection state visuals, path bar, Cmd-L, titles, Gallery and Miller notes, Open in Terminal lands in the folder, server-only menus and Inspector."
    why_human: "Visual layout, animation timing, Reduce Motion, right-to-left."
  - test: "Transfers, delete, drag, edit, Quick Look (items 11-15)"
    expected: "Transfer rows, collision sheet caption, delete alert, New Folder sheet, drag in both directions and out to Finder, edit in TextEdit then save uploads, conflict alert after a terminal change, Not uploaded popover, quit alert, Quick Look limits."
    why_human: "Real drag sessions, alerts and an external editor against a live server."
  - test: "Servers sidebar and Go menu (items 16-18)"
    expected: "Placement in both sidebar styles, row gestures, eject during a large copy, Remove from Servers, Go > Disconnect from Server enablement and rebinding, Help rows."
    why_human: "Visual and interactive."
  - test: "Localization (item 19)"
    expected: "Transfer title, status-bar count and quit alert read naturally in Arabic, German and Japanese."
    why_human: "Native-speaker judgment."
  - test: "Website Features page (item 20)"
    expected: "Servers group renders at about 1280 px and about 390 px wide."
    why_human: "Layout check in a browser."
  - test: "Remote locations never reach Recent Folders or Recents (item 21)"
    expected: "After browsing a server, neither list shows a server path."
    why_human: "The guard exists (NavigationState.swift:750 `url.isFileURL`, RecentItems.swift:29) but no test asserts it."
  - test: "Review-fix behaviours flagged 'requires human verification' in 23-REVIEW-FIX.md: CR-01, CR-02, WR-02, WR-04, WR-11, WR-14, plus WR-13"
    expected: "Replace and edit uploads never leave the server item partial or missing when stopped; a queued second sign-in prompt is not stranded; a server rename never replaces a taken name; two opens of one file share a fetch; Cmd-Delete in a rename or filter field edits text rather than opening Delete Permanently."
    why_human: "Each is covered by an integration or unit test, except WR-13, which is a one-line UI change with no test."
  - test: "Release-build timing of a 100,000-entry listing (item 22, optional)"
    expected: "Lists completely; debug-build figure was 45 s."
    why_human: "Performance feel."
---

# Phase 23: Network Connections: SFTP Verification Report

**Phase Goal:** Users can open an SFTP server in a tab or split pane, move files both ways and edit remote files in their usual apps, using their existing SSH setup. Last feature before 1.1.0 (GitHub #1).
**Verified:** 2026-12-04T13:00:00Z
**Status:** human_needed
**Re-verification:** No, initial verification

## Method and limits

- Read every PLAN's `must_haves`, the ROADMAP success criteria, REQUIREMENTS.md, 23-CONTEXT.md, 23-REVIEW.md, 23-REVIEW-FIX.md and 23-15-SUMMARY.md. Checked claims against source, not against SUMMARY text.
- `gsd-tools verify.artifacts` and `verify.key-links` were run on all 15 plans. All artifacts pass. Two key links reported "pattern is not valid RE2" (23-02 SharkApp to ConnectToServerView, 23-07 InspectorPanelView to FileMetadata). I checked both by hand: `SharkApp.swift:177` calls `ConnectToServerView(workspace: appDelegate.workspace)` and `InspectorPanelView.swift:314` calls `FileMetadata(remote: item)`. Both are wired.
- Per instruction I did not run `scripts/run.sh` or any `sshd`, and did not touch `~/.ssh` or the keychain. The SFTP integration tests start a throwaway `sshd`, so I did not re-run them. For behaviour-dependent truths I relied on the orchestrator's report that `swift test` is green (569 XCTest, 5 skipped, 76 Swift Testing) and `swift build --disable-default-traits` builds, and I confirmed by name that the covering tests exist and test the stated invariant.
- Refreshed after commit 4063703 (`fix(sftp): reject CR LF pairs in batch paths`): `SFTPBatch.quote` now checks `unicodeScalars` (`SFTPService.swift:17`), `testQuoteIsExactlyDoubleQuotesWithBackslashAndQuoteEscaped` has a CR LF case, and the security audit finding T-23-02 is closed (23-SECURITY.md is now SECURED). I confirmed the guard in source; I did not re-run the test. Status stays human_needed.
- No `probe-*.sh` scripts exist and no plan declares one, so Step 7c does not apply.

## Goal Achievement

### Observable Truths

| # | Truth | Status | Evidence |
|---|-------|--------|----------|
| 1 | SC1: `sftp://user@host/path` or an ssh-config alias connects with the user's keys, agent and config. Host keys and passwords are asked natively. A changed host key is refused with an explanation. | VERIFIED | System `/usr/bin/ssh` driven with `-fNM`, `ControlPersist=10m`, `ConnectTimeout=15`, `ServerAliveInterval=15`, `ServerAliveCountMax=3`, `StrictHostKeyChecking=ask` (`SFTPService.swift:112-114`). `SSH_ASKPASS` plus `SSH_ASKPASS_REQUIRE=force` point at Shark's own binary (`:128`), and `Launcher.swift` is the entry. Parser in `ConnectToServerView.swift:163-176` calls `workspace.openServer`. Tests: `testPassphraseKeyConnectsThroughHelper`, `testUnknownHostKeyTrustWritesKnownHosts`, `testChangedHostKeyIsRefused`, `testCancelEndsAttempt`, `SSHConfigHostsTests`. `RemoteFailure.swift:30` builds the `ssh-keygen -R` fix. Package.swift unchanged, so no new dependency. |
| 2 | SC2: One pane shows a remote folder, the other a local one. Listing, sorting, navigation, path bar and tabs work. Every open and refresh reflects the server's current contents. | VERIFIED | `NavigationState.swift:410` routes `sftp` URLs to `SFTPService.shared.list`, which runs `ls -la` over the master on every call. There is no cache layer: `list` returns `LsParser.parse` output directly, and FSEvents and free-space lookups are skipped for remote panes. Tests: `testPaneListsRemoteFolder`, `testSymlinkedFolderOpensAndUpReturns`, `testOpenServerListsHome`, `testDroppedServerShowsStateAndReconnects`, `LsParserTests` (9), `SFTPLocationTests`. 100,000-entry backstop passed. |
| 3 | SC3: Drag and copy/paste transfer files and folders both ways with progress, cancel and Replace/Keep Both/Skip. Remote rename, new folder and confirmed permanent delete work. | VERIFIED (automated) | `SFTPTransfers` has a 2-per-server limiter, uploads under a hidden `.shark-partial` name and renames into place (CR-01), and relays between servers. Tests: `testPasteUploadsIntoRemotePane`, `testDropUploadsIntoRemotePane`, `testDropInsideServerMoves`, `testReplaceWithApplyToAllAsksOnce`, `testStoppedReplaceKeepsTheServerItem`, `testStoppedFolderUploadLeavesNothing`, `testLimiterRunsTwoPerServerAndMakesTheThirdWait`, `testRenameRemoteFile`, `testRenameRefusesTakenName`, `testNewFolderOnServer`, `testDeletePermanentlyNeverFollowsLinks`. The delete alert and the real drag are in the human list (U1, U2). |
| 4 | SC4: Double-clicking a remote file opens a fresh copy in its default app. Each save uploads back without prompts. Failures are reported. | VERIFIED (automated) | `DirectoryView.swift:608` and `SharkApp.swift:386` call `RemoteEditCache.shared.open`, which fetches into a 0700 per-session folder and calls `NSWorkspace.shared.open`. An FSEvents watcher with a 400 ms debounce uploads through `SFTPService.replaceFile`, which writes a hidden sibling and posix-renames it (CR-02). A conflict prompt appears only when the server copy changed. Failures become a Not uploaded row with Retry that auto-retries on reconnect (`retryPending`). Tests: `testSaveUploads`, `testOpeningAgainFetchesTheServersCurrentBytes`, `testConflictKeepAndOverwrite`, `testNotUploadedRetriesOnReconnect`, `testStoppedSaveKeepsTheServerFileAndRetriesWithoutAConflict`, `testASaveDuringARefetchIsKept`. See Warning W1 on one corner of "fresh copy". |
| 5 | SC5: Recent servers persist without secrets. Disconnect, dropped connections and auth failures are clear and recoverable. The App Store build shows no SFTP entry points. | VERIFIED | `SavedServers` stores only `SFTPServer` and path in UserDefaults. Keychain is separate, opt in, and written only after a successful connect. `RemoteFailure` classifies 12 states, with `RemoteConnectionStateView` and Reconnect. Every SFTP source file is wrapped in `#if Sparkle`. The two partial exceptions are deliberate: `RemoteFailure.swift` shares the type because `NavigationState` observes it, and `RemoteDrag.swift` shares a UTType. `ConnectToServerView`, the sidebar section, `Disconnect from Server` (ShortcutStore) and the quit hook are gated. 23-15 recorded 0 `SFTPService` strings in the `--disable-default-traits` binary and 3 in the default one. I did not rebuild the binaries, and the orchestrator confirms the build passes. Tests: `testDisconnectedPaneStaysUntilReconnect`, `testReconnectAfterExit`, `testCancelConnectingStopsAStuckConnect`, `RemoteFailureTests` (14), `SavedServersTests`. |
| 6 | SC6: PRODUCT.md, Help, features catalog, CHANGELOG and all 8 Localizable.strings updated. `swift test` passes. Verified against a real local sshd. | VERIFIED | `PRODUCT.md:34` describes SFTP via system OpenSSH, DMG and Homebrew only. `DESIGN.md:197` has `## 9. Servers (SFTP)`. `CHANGELOG.md` `[Unreleased]` starts with a 4-bullet User Changelog. `features.ts:123` has the `servers` group. `HelpView.swift` has `serverDragBindings` and `serverSidebarBindings`. `Disconnect from Server` is present in all 8 `Localizable.strings`. `LocalizationTests` has `testSourceKeysAreInCatalog` and `testPluralKeysMatchAcrossLanguages`. Integration tests ran against `ThrowawaySSHD` (per the orchestrator). |
| U1 | Sheets and alerts (credential, host key, conflict, delete, quit) present as specified | PRESENT_BEHAVIOR_UNVERIFIED | Wired (`ContentView` sheet bound to `AskpassBroker.current`, `NSAlert` in `RemoteEditCache` and `SharkApp`). Logic tested. Presentation needs a running app. |
| U2 | Drag out to Finder and every drop site accept server items | PRESENT_BEHAVIOR_UNVERIFIED | `FileDragSource.swift:91` writes `RemoteFilePromiseProvider`, and `FileDragSelection.normalized` keeps sftp URLs. `fulfilPromise` tested. A real drag session is untested. |
| U3 | Quick Look panel shows the cached server file | PRESENT_BEHAVIOR_UNVERIFIED | `QuickLookCoordinator` wired to `RemoteEditCache.previewFolder`. Size limit and cancel tested. Panel is not. |
| U4 | Servers sidebar gestures, states and eject | PRESENT_BEHAVIOR_UNVERIFIED | `PlacesSidebarView.swift:194` places `ServersSidebarSection`. Underlying disconnect tested. Gestures and visuals are not. |
| U5 | Quit with transfers or edits pending (terminateLater flow) | PRESENT_BEHAVIOR_UNVERIFIED | `SharkApp.swift:94-112` warns, awaits `SFTPConnections.shutDown()`, then replies. 23-REVIEW-FIX says it was not exercised in the running app. |

**Score:** 6/11 truths verified (5 present and wired, behavior unverified). U1 to U5 are UI-behaviour truths that no automated test can exercise. They are not failures.

### Required Artifacts

| Artifact | Expected | Status | Details |
|----------|----------|--------|---------|
| All `must_haves.artifacts` for plans 23-01 to 23-15 | Exist, substantive, contain the declared pattern | VERIFIED | `verify.artifacts` gave all passed (5/5, 3/3, 6/6, 3/3, 2/2, 2/2, 2/2, 2/2, 1/1, 2/2, 2/2, 1/1, 1/1, 1/1, 6/6). The SFTP source totals about 2,500 lines. I read `SFTPService` and `RemoteEditCache` in full: real implementations, no stubs. |
| `Tests/SharkTests/ThrowawaySSHD.swift` and the 11 SFTP test files | Throwaway sshd fixture and tests | VERIFIED | Present. About 150 SFTP-related test functions across the files. |

### Key Link Verification

| From | To | Via | Status | Details |
|------|----|-----|--------|---------|
| NavigationState | SFTPService.list | `url.scheme == "sftp"` | WIRED | `NavigationState.swift:410` |
| NavigationState | SFTPTransfers.run | transfer helper | WIRED | `NavigationState.swift:1265` |
| ConnectToServerView | WorkspaceState.openServer | connect() | WIRED | `ConnectToServerView.swift:176` |
| DirectoryView, SharkApp | RemoteEditCache.open | openActivated | WIRED | `DirectoryView.swift:608`, `SharkApp.swift:386` |
| FileDragSource | RemoteFilePromiseProvider | remote drags | WIRED | `FileDragSource.swift:91` |
| PlacesSidebarView | ServersSidebarSection | section placement | WIRED | `PlacesSidebarView.swift:194` |
| SharkApp | RemoteEditCache and SFTPConnections | applicationShouldTerminate | WIRED | `SharkApp.swift:94-112` |
| Terminal menu | openRemoteTerminal, prepareRemoteSession | Open in Terminal | WIRED | `verify.key-links` 3/3 on 23-06 |
| All other declared key links (13 more plans) | | | WIRED | `verify.key-links` reported all verified except the two RE2 pattern errors, which I resolved by hand above. |

### Data-Flow Trace (Level 4)

| Artifact | Data Variable | Source | Produces Real Data | Status |
|----------|---------------|--------|--------------------|--------|
| Remote pane items | `items` | `SFTPService.list`, then `sftp -b - ls -la` over the ControlMaster, then `LsParser.parse` | Yes, a live server read each time | FLOWING |
| Inspector (remote) | `metadata` | `FileMetadata(remote:)` built from the listed `FileItem` | Yes | FLOWING |
| Servers sidebar | `SavedServers.servers` | UserDefaults, written by `remember` on connect | Yes | FLOWING |
| Transfers status bar | `operations` | `SFTPTransfers.shared.operations` | Yes | FLOWING |

### Behavioral Spot-Checks

| Behavior | Command | Result | Status |
|----------|---------|--------|--------|
| Engine options and askpass wiring present | grep `SFTPService.swift` | `ControlPersist=10m`, `ConnectTimeout=15`, `ServerAlive*`, `StrictHostKeyChecking=ask`, `SSH_ASKPASS_REQUIRE=force` | PASS |
| Covering tests exist for each behaviour-dependent truth | grep `func test...` across `Tests/SharkTests` | Present, including all the review-fix tests | PASS |
| Full suite and App Store build | Not re-run by me | Reported green by the orchestrator (569 XCTest with 5 skipped, 76 Swift Testing, `--disable-default-traits` builds) | SKIPPED (sshd tests are barred for me) |

### Probe Execution

SKIPPED: no probes declared or present.

### Requirements Coverage

| Requirement | Source Plans | Description | Status | Evidence |
|-------------|--------------|-------------|--------|----------|
| SFTP-01 | 23-01, 23-02, 23-03, 23-04, 23-14, 23-15 | Connect to Server accepts sftp addresses and aliases; system OpenSSH; native prompts; no plaintext secrets | SATISFIED (sheet visuals human) | SC1 evidence. Keychain-only storage in `KeychainStore`, and `SavedServers` holds no credential. |
| SFTP-02 | 23-01, 23-02, 23-05, 23-06, 23-07, 23-12, 23-14, 23-15 | Tab or split pane browses a remote folder like a local one; always reads current state | SATISFIED | SC2 evidence. No cache, and FSEvents is off for remote panes. |
| SFTP-03 | 23-08, 23-09, 23-10, 23-14, 23-15 | Copy and move both ways by drag and paste with progress, cancel, collision choices; rename, new folder, confirmed permanent delete | SATISFIED (real drag session human) | SC3 evidence. |
| SFTP-04 | 23-11, 23-14, 23-15 | Open remote file in default app; saves upload; each open fetches a fresh copy | SATISFIED with warning W1 | SC4 evidence. |
| SFTP-05 | 23-02, 23-04, 23-13, 23-14, 23-15 | Recent and saved servers in Connect to Server and sidebar; can be disconnected; clear errors and reconnect path | SATISFIED (sidebar interaction human) | SC5 evidence. |

All five IDs appear in plan frontmatter and in REQUIREMENTS.md, with no orphans. REQUIREMENTS.md still shows SFTP-01..05 as `[ ]` and `Pending`. The 23-15 SUMMARY left that to the orchestrator, so tick them after the human items pass.

### Anti-Patterns Found

| File | Line | Pattern | Severity | Impact |
|------|------|---------|----------|--------|
| 60 changed source files | n/a | TBD, FIXME, XXX, TODO, HACK, placeholder | None found | Clean, so no debt-marker blocker |

`ponytail:` comments in `SFTPService.swift:261` and `:283` are documented ceilings, not stubs.

### Review Findings (23-REVIEW.md and 23-REVIEW-FIX.md)

- 2 critical and 14 warning findings were in scope. 15 were fixed, each in its own commit, and I confirmed the new symbols exist: `replaceFile`, `linkTarget`, `partialSibling` (`.shark-partial`), `shutDown`. WR-10 was skipped with a probe-based argument and a regression test (`testQuotingAndGlobNames`), which I accept.
- The 7 Info findings were left open by design: IN-01 to IN-07. None blocks a roadmap criterion. See the warnings below.

### Human Verification Required

Run 23-15-SUMMARY.md "Human verification owed" items 1 to 22 in light and dark mode, plus the review-fix confirmations listed in the frontmatter. In summary:

1. Connect and sign-in sheets with a real password server, and Remember in Keychain round trip (items 1 to 5).
2. Remote pane states, path bar, Cmd-L, terminal, menus and Inspector (items 6 to 10).
3. Transfers, delete alert, New Folder sheet, drag both ways and out to Finder, edit in TextEdit with conflict, Not uploaded, quit alert and Quick Look (items 11 to 15).
4. Servers sidebar and Go > Disconnect from Server (items 16 to 18).
5. Arabic, German and Japanese wording (item 19) and the website at about 1280 px and about 390 px (item 20).
6. Recents guard (item 21) and the optional release timing (item 22).
7. Quit via terminateLater (U5) and Cmd-Delete inside a rename or filter field (WR-13).

### Gaps Summary

No blocking gaps. All five SFTP requirements and all six ROADMAP success criteria have code, wiring and automated behavioural evidence. The status is `human_needed` because five UI-behaviour truths (sheets and alerts, real drag sessions, the Quick Look panel, sidebar gestures, the quit flow) cannot be exercised without a running app and a live server.

**Warnings (not blockers, not counted as gaps):**

- **W1 (SFTP-04, "each open fetches a fresh copy").** `RemoteEditCache.open` (line 88) reopens the local copy without fetching when that entry still holds an unsent edit (`uploading || holdsEdit`). This is deliberate, to avoid overwriting the user's edit, and the code comment says so. But after Keep Server Copy (IN-05) the user keeps seeing their own version rather than the server's. The requirement text is met for every file without a pending edit. Decide whether to accept this (add an override) or relabel or re-fetch per IN-05.
- **W2 (IN-01).** A Keychain secret the server rejects is not deleted, so later connects retry a known-bad password. Possible fail2ban noise.
- **W3 (IN-04).** `ls -la` names with non-printable characters come back sftp-escaped, so later operations on them fail with "No such file". An edge case.
- **W4 (IN-03, IN-06, IN-07, IN-02).** Terminal fallback `ssh -t` has no `SSH_AUTH_SOCK`. `cancelAll` polls. A keyboard-interactive prompt can imitate the host-key sheet (the default is Cancel). A rare sheet-binding race. None is user-reproducible in the happy path.
- **W5.** "Remote locations never reach Recents" has a guard (`url.isFileURL`) but no asserting test.

None of these contradicts a roadmap success criterion. Consider W1 and W2 for a follow-up before the 1.1.0 tag.

---

_Verified: 2026-12-04T13:00:00Z_
_Verifier: Claude (gsd-verifier)_
