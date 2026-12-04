---
phase: 23
slug: network-connections-sftp
status: SECURED
threats_total: 42
threats_closed: 40
threats_open: 0
threats_open_nonblocking: 2
asvs_level: 1
block_on: high
audited: 2026-12-04
---

# Phase 23 Security Audit: Network Connections (SFTP)

**Verdict: SECURED** (after 4063703 fixed T-23-02). Original audit verdict: OPEN_THREATS. One high-severity threat (T-23-02) is open and blocks, because the batch quoting control it declares has a defect. Two medium threats (T-23-12, T-23-30) are open and do not block under `block_on: high`.

## Method and counting

- Scope: the 41 registered threats T-23-01 to T-23-41 plus T-23-SC (one aggregated supply-chain entry covering the 15 plans), taken from every `23-*-PLAN.md` `<threat_model>`. SUMMARY threat flags, `23-REVIEW.md` and `23-REVIEW-FIX.md` (fixes made after the plans) were read, and each verdict reflects the code at HEAD `2edb5b2`, not the plan text.
- ASVS level 1: a mitigation counts as present only when the code in the cited file implements it. For T-23-02, T-23-12 and T-23-30 I also traced the data flow, because a grep match alone would have passed them.
- `threats_open` counts only open threats with severity at or above `block_on` (high). Open medium or low threats are listed below and counted in `threats_open_nonblocking`. A missing severity would count as critical; none was missing.
- `threats_closed` (39) = 42 minus the three open threats. It includes T-23-18, an accepted risk (see the log below).
- Two builds were made in the scratchpad only (`swift build --disable-default-traits` and a default `swift build`). No source file was modified. I did not run `swift test`; test names below are cited from the test sources, and the plan and fix reports record them as passing.
- Runtime behaviour that the fix report marks "requires human verification" (CR-01, CR-02, WR-02, WR-04, WR-11, WR-14, and the quit flow in the running app) was verified here in code only.

## Threat verification

| Threat ID | Category | Severity | Disposition | Status | Evidence |
|-----------|----------|----------|-------------|--------|----------|
| T-23-01 | Elevation of Privilege | high | mitigate | CLOSED | `SFTPLocation.swift:180-196` (`isClean` rejects empty, leading "-", whitespace and control characters; user, host and alias validators), `:165` port 1...65535, `:172` URL path control characters; `SFTPService.swift:117` and `:166`, `:174`, `:188`, `:340` put `--` before the destination |
| T-23-02 | Tampering | high | mitigate | CLOSED (fixed in 4063703: guard checks unicodeScalars; CR LF case added to the quote test) | `SFTPService.swift:16-20`: the guard compares each `Character` with "\n", "\r" and NUL. A CRLF pair is one Swift `Character` equal to none of them, so `"a\r\nrm x"` passes `quote`. See Open threats. |
| T-23-03 | Elevation of Privilege | high | mitigate | CLOSED | `SFTPService.swift:72-81` (per-launch folder, random name, `0o700`), `:93` `precondition` on path length; `SFTPLocation.swift:280` `maxLength = 86` |
| T-23-04 | Spoofing | medium | mitigate | CLOSED | `LsParser.swift:11` splits on `isNewline`, `:65-66` keeps the last component and drops empty, "." and ".."; names are never given to a shell |
| T-23-05 | Information Disclosure | high | mitigate | CLOSED | `SFTPLocation.swift:106-107` drops the password component; `SavedServers.swift:6-12` stores user, host, port and path only; `SavedServersTests.swift:49` asserts no password in the stored JSON |
| T-23-06 | Tampering | medium | mitigate | CLOSED | `SSHConfigHosts.swift:16-27` extracts Host names and drops `*`, `?` and `!` patterns; a chosen alias is parsed by `SFTPAddress.parse` (`ConnectToServerView.swift:166`, `SFTPLocation.swift:138`, `:194` `isValidAlias`, which rejects a leading "-") |
| T-23-07 | Spoofing | medium | mitigate | CLOSED | Restored tabs connect through `ensureConnected` when shown (`WorkspaceState.swift:48`, `NavigationState.swift:696`), and every connect uses `StrictHostKeyChecking=ask` (`SFTPService.swift:114`) |
| T-23-08 | Denial of Service | low | mitigate | CLOSED | `SSHConfigHosts.swift:7` and `:33-35` (1 MB read cap, errors return an empty list); `SSHConfigHostsTests.swift:28` and `:36` (200 hosts) |
| T-23-09 | Spoofing | high | mitigate | CLOSED | `AskpassIPC.swift:110` socket `chmod 0600` inside the 0700 folder (`SFTPService.swift:72-81`), `:176` `getpeereid` uid check, `:85-93` constant-time token compare over every live token, `:156-157` unknown token gets cancel, `:60-62` token dropped when the attempt ends; `SFTPService.swift:66-68` 32 random bytes per attempt |
| T-23-10 | Information Disclosure | high | mitigate | CLOSED | The ssh child environment carries only the socket path, token, server label and attempt id (`SFTPService.swift:129-131`); `AskpassBroker.swift:118-123` saves to the Keychain only on success and only from `pending` (typed with Remember ticked; a code is never put there); no `print`, `NSLog` or logger call exists under `Services/SFTP` |
| T-23-11 | Spoofing | high | mitigate | CLOSED | `AskpassSheets.swift:208-210` Cancel is `.defaultAction` on the host-key sheet; the fingerprint is shown at `:224-228`; `SFTPService.swift:114` `StrictHostKeyChecking=ask`; `AskpassIntegrationTests.swift:89` (trust writes known_hosts) and `:108` (a changed key is refused) |
| T-23-12 | Information Disclosure | medium | mitigate | **OPEN (non-blocking)** | Passphrase items are bound to the typed-for server (`AskpassClassifier.swift:47-60`, `KeychainStore.swift:61-67`), and server text is `Text(verbatim:)` (`AskpassSheets.swift:131`, `:233`). The 120 character cap (`AskpassClassifier.swift:14`, `:27`) applies only to the one-time-code label. The host-key fallback at `AskpassSheets.swift:231-236` shows `model.prompt` verbatim and uncapped. See Open threats. |
| T-23-13 | Denial of Service | medium | mitigate | CLOSED | `AskpassBroker.swift:35` `maxPromptsPerAttempt = 5`, enforced at `:70-71`; non-matching prompts go to the one-time-code field and are never answered with a guess (`AskpassClassifier.swift:16-28`); `AskpassIntegrationTests.swift:72` `testCancelEndsAttempt` |
| T-23-14 | Spoofing | medium | mitigate | CLOSED | `RemoteConnectionStateView.swift:191-193` last 5 lines in `Text(verbatim:)`; `RemoteFailure.swift:74` `suffix(5)`; details start collapsed (`:95` `showingDetails = false`) and are never auto-expanded |
| T-23-15 | Tampering | medium | mitigate | CLOSED | `RemoteFailure.swift:27-30` builds the command from the parsed `SFTPServer` (not stderr) and `shellQuoted` (`PTYSession.swift:176`); `RemoteFailureTests.swift:39` and `:57` |
| T-23-16 | Spoofing | high | mitigate | CLOSED | `RemoteConnectionStateView.swift:57-58` no Reconnect or accept action for Host Key Changed; `AskpassIntegrationTests.swift:108`; `RemoteFailureTests.swift:113` |
| T-23-17 | Tampering | medium | mitigate | CLOSED | `SFTPLocation.swift:211-213` `RemotePathInput.resolve` rejects control characters through `unicodeScalars` (so it sees CR and LF separately); addresses go through `SFTPAddress.parse` (`:127`); resolved paths reach sftp only through `SFTPBatch.quote` |
| T-23-18 | Denial of Service | low | accept | CLOSED (accepted) | Recorded in the Accepted risks log below. Behaviour matches the stated rationale: a link opens one `cd` per user action and never recurses (`NavigationState.swift:797-809`), and recursive delete never descends into links (`SFTPService.swift:303-317`) |
| T-23-19 | Tampering / Elevation | high | mitigate | CLOSED | `SFTPService.swift:330-331` wraps the path in `String.shellQuoted` (`PTYSession.swift:176`, single quotes, embedded `'` escaped); `$SHELL` is intentionally left for the remote shell |
| T-23-20 | Tampering | medium | mitigate | CLOSED | Every ssh and sftp call is built as an argv array with the destination after `--` (`SFTPService.swift:117`, `:166`, `:174`, `:188`, `:340`); host and user come from a validated `SFTPLocation` (`SFTPLocation.swift:46-47`) |
| T-23-21 | Tampering | medium | mitigate | CLOSED | `NavigationState.swift:1671-1673` `trashSelected` returns for remote panes; `FileOperationsService.swift:145` and `:195` refuse non-file URLs (WR-07 fix) |
| T-23-22 | Information Disclosure | low | mitigate | CLOSED | `NavigationState.swift:233-236` `searchScope` is forced back to `.folder` on a remote pane; `:240-247`, `:415`, `:424` do the same on navigation |
| T-23-23 | Tampering | high | mitigate | CLOSED, depends on T-23-02 | Every transfer line routes its path through `SFTPBatch.quote` (`SFTPService.swift:216`, `:311`, `:316` and the get, put and rename lines); each is a non-dash line, and a CRLF path leaves an unterminated quote that aborts the batch (tested with a local `sftp -D`). Fixing T-23-02 removes the residual gap. |
| T-23-24 | Tampering | high | mitigate | CLOSED | `SFTPTransfers.swift:557-559` `child` appends the listed name to the chosen folder; `LsParser.swift:65-66` keeps the last component and drops "." and ".."; `SFTPTransfers.swift:243-246` `fulfilPromise` refuses an existing destination (WR-05) |
| T-23-25 | Denial of Service / data loss | medium | mitigate | CLOSED | `CollisionSheet.swift:47` warns that replacing on a server cannot be undone; uploads and relays land under a hidden `.shark-partial` name and are renamed in only when complete (`SFTPTransfers.swift:467-524`, CR-01); `:533` `removeMovedSources` runs only after the copy; `SFTPService.swift:303-317` never follows links |
| T-23-26 | Information Disclosure | low | mitigate | CLOSED | `FileClipboardService.swift:19-21`, `:33-37` remote URLs stay on the internal clipboard and are never written to the pasteboard; `:42-45`, `:67` expire when the pasteboard change count moves |
| T-23-27 | Tampering | high | mitigate | CLOSED, depends on T-23-02 | `FileOperationsService.swift:103-108` `validateName` (empty, ".", "..", "/", ":", over 255 bytes); `NavigationState.swift:1424-1460` rename and New Folder validate, then quote; `SFTPService.swift:285` `rename(replacing:)` checks for a taken name first (WR-11). `validateName` does not reject control characters, so the CRLF defect in T-23-02 applies to these lines too. They are non-dash lines, so the batch aborts. |
| T-23-28 | Tampering / data loss | high | mitigate | CLOSED | `NavigationState.swift:1400-1407` always confirms, `:1460-1466` Cancel is the first button and so the default; `SFTPService.swift:303-317` `rm` for non-folders and links, depth-first `rmdir`, links never walked; `SFTPIntegrationTests.swift:626` `testDeletePermanentlyNeverFollowsLinks` |
| T-23-29 | Tampering / data loss | high | mitigate | CLOSED | `FileDragSource.swift:107-109` outside-app mask is `.copy` only for server items; `SFTPTransfers.swift:243-250` `fulfilPromise` writes only to the receiver's URL with the listed name and removes partial files; `LsParser.swift:65-66` |
| T-23-30 | Spoofing | medium | mitigate | **OPEN (non-blocking)** | `SFTPConnections.swift:25` `knows` and `RemoteDrag.swift:49-54` `DroppedURL.accepting` guard only the `DroppedURL` importers. Four other entry points accept any parseable sftp URL. See Open threats. |
| T-23-31 | Information disclosure | medium | mitigate | CLOSED | `RemoteEditCache.swift:122-124` and `:133-135` (0700 session root and per-file folders), `:141-148` (0700 preview folders), `:335-342` `clear()` removes the root; root name carries a UUID under the per-user temp folder |
| T-23-32 | Tampering | high | mitigate | CLOSED | `RemoteEditCache.swift:13` `EditConflict`, `:203` conflict check before every upload, `:278` Keep Server Copy is the first button; saves go through `SFTPService.replaceFile` (`SFTPService.swift:263`, temp sibling then rename) |
| T-23-33 | Denial of service / data loss | medium | mitigate | CLOSED | `SharkApp.swift:93-112` quit prompt with Cancel first, `.terminateLater`, `shutDown()` then `clear()` only afterwards; `RemoteEditCache.swift:239` counts saving, uploading, Not uploaded and held edits; `:318-328` the prompt text |
| T-23-34 | Denial of service | low | mitigate | CLOSED | `RemoteEditCache.swift:164-170` 400 ms debounce, `:177-186` one upload in flight plus one queued, `:191` events equal to the synced state are ignored |
| T-23-35 | Denial of service / information disclosure | medium | mitigate | CLOSED | `QuickLookCoordinator.swift:151-161` 50 MB limit (`decide`), `:40` a link is judged by its target, `:47-50` cancel check and over-limit notice, `:66-70` and `:80-84` cancel by Space or Esc, `:55` and `RemoteEditCache.swift:141-148` 0700 preview folders removed by `clear()`; `RemoteEditTests.swift:37-41`, `:165`, `:180` |
| T-23-36 | Information disclosure | medium | mitigate | CLOSED | `ServersSidebarSection.swift:49-53` `forget` calls `KeychainStore.deleteAll(for:)`; both Remove paths use it (`:156`, `ConnectToServerView.swift:150`); `KeychainStore.swift:61-67` matches the exact server label; `ServersSidebarTests.swift:50` `testRemoveServerDeletesSecrets` |
| T-23-37 | Tampering / data loss | medium | mitigate | CLOSED | `SFTPConnections.swift:52-56` asks while transfers run (Cancel first, `:77-78`), then cancels them; `SFTPIntegrationTests.swift:242-290` `testDisconnectCancelsTransfers` proves a declined prompt changes nothing and an accepted one leaves no partial file |
| T-23-38 | Denial of service | low | mitigate | CLOSED | `LocalizationTests.swift:17-33` token parity for every language, `:70-75` and `:82-109` plural keys and formats with real values, `:111-123` plural rules |
| T-23-39 | Elevation of privilege | high | mitigate | CLOSED | Independent check, scratch builds. `swift build --disable-default-traits`: `strings` finds 0 matches for SFTPService, SFTPConnections, SFTPTransfers, RemoteEditCache, AskpassBroker, KeychainStore, "Disconnect from Server", StrictHostKeyChecking, SSH_ASKPASS and ControlMaster. Default build (positive control): SFTPService 3, SFTPConnections 3, RemoteEditCache 5, AskpassBroker 4, "Disconnect from Server" 1, StrictHostKeyChecking 1, SSH_ASKPASS 2. 12 of the 13 files under `Services/SFTP` are wrapped whole in `#if Sparkle`; `RemoteFailure.swift` leaves only its plain enum (`:1-16`, no ssh code) outside and gates the classifier from `:18`. |
| T-23-40 | Information disclosure | medium | mitigate | CLOSED | Docs added since `b6c5062` use only `user@host`, `sftp://user@host:port/path` and `~/.ssh/config` (`CHANGELOG.md`, `website/src/data/features.ts`, `website/src/pages/llms.txt.ts`); the 100k listing runs only with `SHARK_LARGE_SFTP=1` (`SFTPIntegrationTests.swift:659-661`) under the throwaway sshd folder that `stop()` removes (`ThrowawaySSHD.swift:59`, `:157-166`) |
| T-23-41 | Repudiation | low | mitigate | CLOSED | Every server claim is marked DMG and Homebrew only: `CHANGELOG.md` User Changelog and Added entries, `features.ts` Servers (SFTP) group description and the Connect and Local volumes entries, `llms.txt.ts` |
| T-23-SC | Tampering | high | mitigate | CLOSED | `git diff b6c5062 HEAD -- Package.swift Package.resolved` is empty; the only tools used are `/usr/bin/ssh`, `/usr/bin/sftp`, `/usr/bin/ssh-keygen` and system frameworks |

## Open threats

### Blocking (severity high, at or above block_on)

**T-23-02: `SFTPBatch.quote` does not reject a CR LF pair** (`Sources/Shark/Services/SFTP/SFTPService.swift:16-20`)

```swift
guard !path.contains(where: { $0 == "\n" || $0 == "\r" || $0 == "\u{0}" }) else { throw SFTPError.unsafePath }
```

- Swift treats "\r\n" as one `Character`, and it equals neither "\n" nor "\r". `quote("/a\r\nrm /victim")` returns a string instead of throwing. I compiled and ran this to confirm it.
- sftp reads its batch with `fgets`, so the LF still ends the line. In local experiments (`sftp -D /usr/libexec/sftp-server -b -`):
  - On a line starting with "-" (errors ignored), the injected second line runs: `rm` executed, and a `!touch` line ran a local command.
  - On an ordinary line, the unterminated quote aborts the whole batch, so no injection happened.
- Reachability today: the only dash-prefixed batch line is `SFTPService.swift:216` (`isDirectory`, used by `NavigationState.swift:800` and `SFTPTransfers.swift:479`). No path source can currently put a CR LF into it: listing names are split on `isNewline` (`LsParser.swift:11`), typed paths and addresses reject control characters (`SFTPLocation.swift:172`, `:213`), and the temporary upload name is generated. Note that `SFTPLocation(url:)` (`:46-47`) validates host and user but not the path.
- The declared mitigation ("paths with \n, \r or NUL throw unsafePath") is still wrong, and the next dash-prefixed line or new path source would make it exploitable. The test at `Tests/SharkTests/SFTPIntegrationTests.swift:338-339` covers `"\n"`, a lone `"\r"` and NUL, but no CR LF.
- Suggested fix (not applied, since sources are read-only): test the unicode scalars, for example `path.unicodeScalars.contains { $0 == "\n" || $0 == "\r" || $0 == "\u{0}" }`, or use `Character.isNewline`. Add `"/a\r\nb"` to the test's list of bad paths.
- Once fixed, T-23-23 and T-23-27 carry no residual gap.

### Open, non-blocking (severity medium, below block_on)

**T-23-30: the known-server check is not applied to every drop and paste entry point**

- `RemoteDrag.swift:49-54` (`DroppedURL.accepting`) requires a parseable location on a server that `SFTPConnections.knows` (`SFTPConnections.swift:25`), but only the two `DroppedURL` importers use it (the WR-03 fix).
- These paths take any sftp URL that parses, whatever the host:
  - `PlacesSidebarView.swift:426-434` (`.dropDestination(for: URL.self)` into `acceptDrop`)
  - `FolderTreeRows.swift:73-75` (the same)
  - `FileClipboardService.swift:86-93` `readSystemPasteboardURLs`, used by `NavigationState.paste` (`:1224-1235`)
  - `FileDragSelection.swift` `normalized`, which keeps any parseable sftp URL
- Effect: a crafted link dragged or pasted from another app can make Shark start a connection to a host the user never added. That is the outcome T-23-30 says is refused.
- Limits on the impact: ssh still checks known_hosts with `StrictHostKeyChecking=ask` and the host-key sheet defaults to Cancel; host and user are validated; the drop or paste is the user's own gesture.
- Suggested fix: apply `SFTPConnections.knows` once in `FileDragSelection.normalized` and in the system-pasteboard read, or in `NavigationState.acceptDrop` and `paste`, so every entry point shares the check.

**T-23-12: the host-key fallback shows untrusted prompt text without the 120 character cap**

- `AskpassSheets.swift:231-236`: when the fingerprint regex finds nothing, `Text(verbatim: model.prompt)` shows the whole prompt in a monospaced box. The text is verbatim, never markdown or a localization key, but it is not capped.
- A server that sends keyboard-interactive text containing "(yes/no" can reach this branch and fill the sheet with chosen text (compare review item IN-07). The default button is still Cancel and the answer goes only to that server.
- Suggested fix: apply `prefix(AskpassClassifier.maxPromptLength)` or a line limit in that branch, or classify a host-key prompt only when no authentication is in progress, as IN-07 suggests.

## Accepted risks log

| Threat ID | Severity | Risk accepted | Rationale | Accepted in |
|-----------|----------|---------------|-----------|-------------|
| T-23-18 | low | A symlink loop on the server can send the user round the same folder | A link is opened only on a user action, with one `cd` and no recursion, so the worst case is the same folder opening again. Recursive delete never follows links, so a loop cannot make it run forever. | `23-05-PLAN.md` threat model, recorded here on 2026-12-04 |

## Unregistered flags

No SUMMARY `## Threat Flags` section reports new attack surface outside the register. The 23-13 SUMMARY records T-23-36 and T-23-37 only. Review items from `23-REVIEW.md` that were not fixed (Info findings were out of scope for the fix pass) and touch security, none of which is a registered threat:

- IN-07: a keyboard-interactive prompt can imitate the host-key sheet (overlaps T-23-12 above).
- IN-01: a Keychain secret the server rejects is never deleted, so each later connect retries a known-bad password (repeat failures can count toward fail2ban style lockouts).
- IN-02: the askpass sheet binding setter can cancel the next prompt (not reproduced by the reviewer).
- IN-03: the fallback `ssh -t` in the embedded terminal has no SSH_AUTH_SOCK, a functional limit.
- IN-04: `LsParser` keeps sftp's escaped names; this also means a raw CR or LF cannot arrive through a listing, which supports the T-23-02 reachability analysis above.
- IN-05 and IN-06 are data-handling and robustness notes (stale local copy after Keep Server Copy; `cancelAll` polls), not security gaps.
- WR-10 was skipped as not a bug, and a regression test (`testQuotingAndGlobNames`) covers backslash names. It does not cover CR LF, which is how T-23-02 stayed hidden.

## Next step

Fix the T-23-02 guard (one line plus one test case) and decide on T-23-30 and T-23-12, then re-run `/gsd-secure-phase 23`. With T-23-02 closed, `threats_open` is 0 and the status becomes SECURED, with the two non-blocking items still tracked.
