---
phase: "23"
slug: "network-connections-sftp"
status: draft
nyquist_compliant: false
wave_0_complete: false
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

| Req | Behavior | Test Type | Automated Command | File Exists | Status |
|-----|----------|-----------|-------------------|-------------|--------|
| SFTP-01 | URL / alias / `user@host` parsing, ControlPath length, ssh-config hosts | unit | `swift test --filter SFTPLocationTests` / `SSHConfigHostsTests` | ❌ W0 | ⬜ pending |
| SFTP-01 | Master start, `-O check`, reconnect after `-O exit` | integration | `swift test --filter SFTPIntegrationTests` | ❌ W0 | ⬜ pending |
| SFTP-01 | Askpass prompt classifier, fingerprint extraction | unit | `swift test --filter AskpassClassifierTests` | ❌ W0 | ⬜ pending |
| SFTP-02 | `ls -la` parsing (symlinks, spaces, unicode, dates) | unit | `swift test --filter LsParserTests` | ❌ W0 | ⬜ pending |
| SFTP-02 | Listing through `readDirectory` seam | unit | `swift test --filter NavigationStateTests` | partial | ⬜ pending |
| SFTP-03 | Queue limit 2/server, get/put round trip, rename, mkdir, delete | integration | `swift test --filter SFTPIntegrationTests` | ❌ W0 | ⬜ pending |
| SFTP-03 | `FileDragSelection.normalized` keeps sftp URLs | unit | `swift test --filter FileDragSelectionTests` | extend | ⬜ pending |
| SFTP-04 | Edit-conflict decision | unit | `swift test --filter EditConflictTests` | ❌ W0 | ⬜ pending |
| SFTP-04 | Save uploads; failed upload queued then retried | integration | `swift test --filter SFTPIntegrationTests` | ❌ W0 | ⬜ pending |
| SFTP-05 | Recent/saved servers, session restore keeps sftp tabs | unit | `swift test --filter WorkspaceSnapshotTests` | extend | ⬜ pending |

*Status: ⬜ pending · ✅ green · ❌ red · ⚠️ flaky*

---

## Wave 0 Requirements

- [ ] `Tests/SharkTests/ThrowawaySSHD.swift` — user-level sshd fixture (keys, config, port, ready poll, teardown, skip if `/usr/sbin/sshd` missing)
- [ ] Unit test files listed above
- [ ] First-run probes for research assumptions A1–A4, A8 (recursive `-p`, quoting/glob, read-only overwrite, real prompt strings)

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

- [ ] All tasks have `<automated>` verify or Wave 0 dependencies
- [ ] Sampling continuity: no 3 consecutive tasks without automated verify
- [ ] Wave 0 covers all MISSING references
- [ ] No watch-mode flags
- [ ] Feedback latency < 120s
- [ ] `nyquist_compliant: true` set in frontmatter

**Approval:** pending
