---
phase: "23"
slug: "network-connections-sftp"
status: complete
nyquist_compliant: true
wave_0_complete: true
created: "2026-12-04"
---

# Phase 23 — Validation Strategy

> Per-phase validation contract for feedback sampling during execution. Source: 23-RESEARCH.md § Validation Architecture.

---

## Test Infrastructure

| Property | Value |
|----------|-------|
| **Framework** | Existing `Tests/SharkTests` suite (SwiftPM) |
| **Config file** | `Package.swift` target `SharkTests` |
| **Quick run command** | `swift test --filter <Suite>` |
| **Full suite command** | `swift test` |
| **Estimated runtime** | ~90 seconds |

---

## Sampling Rate

- **After every task commit:** the single relevant `swift test --filter` suite
- **After every plan wave:** `swift test`
- **Before `/gsd-verify-work`:** `swift test` green and `swift build --disable-default-traits` compiles (App Store build without SFTP)
- **Max feedback latency:** 120 seconds

---

## Per-Task Verification Map

| Req | Behavior | Test Type | Automated Command | File | Status |
|-----|----------|-----------|-------------------|------|--------|
| SFTP-01 | URL / alias / `user@host` parsing, ControlPath length, ssh-config hosts, server address entry | unit | `swift test --filter SFTPLocationTests` / `SSHConfigHostsTests` / `ServerAddressTests` | SFTPLocationTests.swift, SSHConfigHostsTests.swift, ServerAddressTests.swift | ✅ green |
| SFTP-01 | Master start, `-O check`, reconnect after `-O exit`, one master under concurrent calls, dropped/cancelled connect | integration | `swift test --filter SFTPIntegrationTests` | SFTPIntegrationTests.swift (+ ThrowawaySSHD.swift) | ✅ green |
| SFTP-01 | Askpass prompt classifier, fingerprint extraction, askpass socket and flow | unit / integration | `swift test --filter AskpassClassifierTests` / `AskpassServerSocketTests` / `AskpassIntegrationTests` | AskpassClassifierTests.swift, AskpassIntegrationTests.swift | ✅ green |
| SFTP-02 | `ls -la` parsing (symlinks, spaces, unicode, dates) | unit | `swift test --filter LsParserTests` | LsParserTests.swift | ✅ green |
| SFTP-02 | Listing through `readDirectory` seam, remote path bar, pane navigation | unit / integration | `swift test --filter NavigationStateTests` / `SFTPIntegrationTests` | NavigationStateTests.swift, SFTPIntegrationTests.swift | ✅ green |
| SFTP-03 | Queue limit 2/server (`SFTPTransferLimiter`), get/put round trip, paste/drop/promise, rename, mkdir, delete | unit / integration | `swift test --filter SFTPTransferTests` / `SFTPTransferUnitTests` / `SFTPIntegrationTests` / `CollisionTransferTests` | SFTPTransferTests.swift, SFTPIntegrationTests.swift, CollisionTransferTests.swift | ✅ green |
| SFTP-03 | `FileDragSelection.normalized` keeps sftp URLs | unit | `swift test --filter FileDragSelectionTests` | FileDragSelectionTests.swift | ✅ green |
| SFTP-03 | Failure paths (disconnect, cancel, partial transfers) | integration | `swift test --filter RemoteFailureTests` | RemoteFailureTests.swift | ✅ green |
| SFTP-04 | Edit-conflict decision | unit | `swift test --filter EditConflictTests` | RemoteEditTests.swift | ✅ green |
| SFTP-04 | Save uploads; failed upload queued then retried; conflict keep/overwrite; discard/clear cache | integration | `swift test --filter RemoteEditTests` | RemoteEditTests.swift | ✅ green |
| SFTP-05 | Recent/saved servers, servers sidebar, session restore keeps sftp tabs | unit | `swift test --filter SavedServersTests` / `ServersSidebarTests` / `SessionStoreTests` / `RecentItemsTests` | SavedServersTests.swift, ServersSidebarTests.swift, SessionStoreTests.swift, RecentItemsTests.swift | ✅ green |

Full `swift test`: 569 tests, 0 failures, 5 skipped (4 opt-in performance tests, 1 opt-in 100k-entry listing `SHARK_LARGE_SFTP=1`; none are SFTP-requirement rows). `swift build --disable-default-traits` compiles.

*Status: ⬜ pending · ✅ green · ❌ red · ⚠️ flaky*

---

## Wave 0 Requirements

- [x] `Tests/SharkTests/ThrowawaySSHD.swift` — user-level sshd fixture (keys, config, port, ready poll, teardown, skip if `/usr/sbin/sshd` missing)
- [x] Unit test files listed above
- [x] First-run probes for research assumptions A1–A4, A8 (recursive `-p`, quoting/glob, read-only overwrite, real prompt strings)

---

## Manual-Only Verifications

| Behavior | Requirement | Why Manual | Test Instructions |
|----------|-------------|------------|-------------------|
| Askpass / host-key / Keychain sheets | SFTP-01 | Native sheets driven by a child ssh process | `bash scripts/run.sh`, connect to the throwaway sshd and to a password server |
| Servers sidebar, eject, Connect to Server suggestions | SFTP-05 | Visual, light and dark | Run app, save and connect a server |
| Drag local↔remote, drag out to Finder, Quick Look | SFTP-03 | AppKit drag cannot run headless | Run app, split pane local/remote, drag both ways |
| Edit in default app, save uploads, conflict prompt | SFTP-04 | Involves another app | Open a remote .txt, edit in TextEdit, save; change server copy and save again |

---

## Validation Sign-Off

- [x] All tasks have `<automated>` verify or Wave 0 dependencies
- [x] Sampling continuity: no 3 consecutive tasks without automated verify
- [x] Wave 0 covers all MISSING references
- [x] No watch-mode flags
- [x] Feedback latency < 120s
- [x] `nyquist_compliant: true` set in frontmatter

**Approval:** approved 2026-12-04
