# Phase 23: Network Connections: SFTP - Research

**Researched:** 2026-12-04
**Domain:** System OpenSSH (`ssh`/`sftp`) as an SFTP engine inside a Swift 6 / SwiftUI macOS file manager
**Confidence:** MEDIUM-HIGH (OpenSSH behaviour probed live against OpenSSH 10.3p1; a few transfer/quoting/glob probes were not run, see Assumptions Log)

<user_constraints>
## User Constraints (from CONTEXT.md)

CONTEXT.md has no `## Decisions` / `## Claude's Discretion` / `## Deferred Ideas` headings. Its whole body is the locked decision set. Copied verbatim:

### Locked Decisions

# Phase 23: Network Connections: SFTP

Goal: browse, transfer and edit files on SSH servers in a tab or pane, as if local (SFTP-01..05, GitHub #1). DMG/Homebrew builds only.

## Engine

- System OpenSSH (`/usr/bin/ssh`, `/usr/bin/sftp`); no new dependency.
- One ssh ControlMaster per server. The socket lives in Shark's temp folder. Each operation runs `sftp -b -` over that master.
- Options: `ConnectTimeout=15`, `ServerAliveInterval=15`, `ServerAliveCountMax=3` and `ControlPersist=10m`.
  - An idle master closes on its own.
  - The tab stays open and reconnects silently on its next action.
- `~/.ssh/config` is honoured because ssh reads it itself.
- Connect to Server lists that file's non-wildcard `Host` entries next to recent servers.
- App Store build: SFTP is compiled out with the same trait switch as Sparkle (`#if Sparkle` / `--disable-default-traits`). The sandbox can't read `~/.ssh`.

## Authentication

- `SSH_ASKPASS` points at the Shark binary in prompt mode. It shows a native secure-field sheet for any prompt: password, key passphrase or one-time code.
- The sheet has a "Remember in Keychain" checkbox. Nothing is stored in plain text, and RecentServers keeps stripping credentials.
- Unknown host key: a sheet shows the SHA256 fingerprint and asks "Trust and connect?". On yes, the key goes into `~/.ssh/known_hosts` (`StrictHostKeyChecking=ask` behaviour).
- Changed host key: refused. The error names the `ssh-keygen -R <host>` fix.

## Browsing

- A remote location is a `NavigationState` mode beside AirDrop/Recents. Items are `FileItem`s with `sftp://user@host:port/path` URLs.
- Each folder is listed with a single `ls -la`, parsed into FileItems. There is no paging, no FSEvents and no cache, so every navigation and reload reads the server again.
- Hidden files follow the global setting. Sorting and the list/icon views behave as they do locally.
- Symlinks show the link badge.
  - Opening a link follows it on the server.
  - Copying a link from the server copies its target, as `sftp get` does.
- Only actions that work remotely are shown. Hidden on remote items: tags, Get Info extras, compress, Trash, Spotlight search, AirDrop/share and Show in Finder.
- Filtering only applies to the current folder; there is no recursive remote search.
- Quick Look: Space downloads the file on demand to the temp cache and previews it, for files under 50 MB. Remote files get no thumbnails and no hover preview; they show generic type icons.
- "Open in Terminal" on a remote folder opens the embedded terminal with `ssh -t host 'cd <path>; exec $SHELL -l'`. It reuses the master, so there is no second login.

## Transfers

- Local→remote and remote→local drag and paste copy by default; ⌘-drag moves. A drag within the same server renames or moves on the server.
- Folders copy recursively (`-r`) and keep modes and mtimes (`-p`). Ownership is not kept.
- Transfers appear in the existing Transfers UI with progress and cancel.
  - Collisions use the existing `pendingCollision` sheet, checked against a fresh listing.
  - At most 2 transfers run at once per server (the FileZilla default); more are queued.
- Dragging out to Finder or other apps uses `NSFilePromiseProvider`.
  - `FileDragSelection.normalized` must stop dropping sftp URLs. This is the highest-risk seam.
- Remote rename and New Folder are supported. Delete is permanent and always asks first, since a server has no Trash.

## Editing

- Opening a remote file fetches a fresh copy into a per-session cache folder and opens it with `NSWorkspace` in its default app, with no prompts.
- That folder is watched, and every save uploads.
  - Before uploading, the server mtime is compared with the one recorded at open. If it changed, Shark asks: Overwrite / Keep server copy.
  - If an upload fails (connection down), the change stays queued and shows as "Not uploaded" in Transfers. It retries on reconnect.
- On quit, Shark warns if uploads are pending, then clears the cache.

## Connections

- Connect to Server accepts:
  - `sftp://[user@]host[:port][/path]`
  - `user@host`
  - a bare ssh-config alias
- Recent servers are listed, plus ssh-config hosts.
- A new **Servers** sidebar section appears only when something is saved.
  - Rows look like volume rows, with an eject button while connected.
  - The context menu offers Connect, Disconnect and Remove.
- Session restore reopens remote tabs and reconnects them; prompts appear only if needed.
- Errors (auth, timeout, host key, permission denied) show a clear message with Reconnect in the pane, not a modal loop.

## Testing

- Unit tests:
  - `ls -la` parsing (including symlinks, spaces, unicode and odd dates);
  - URL and alias parsing;
  - ssh-config host extraction;
  - edit-conflict decision.
- Integration tests start a throwaway `/usr/sbin/sshd` on a random high port.
  - It runs as the current user, with its own host key and authorized key in a temp folder.
  - It is torn down after the tests. No sudo is needed, and Remote Login stays off.
  - The tests are skipped where `/usr/sbin/sshd` is missing.

## Docs to update in the same change

- `PRODUCT.md` (SFTP is now in scope)
- Help / `MouseHelp.zones` (drag bindings)
- `website/src/data/features.ts`
- `CHANGELOG.md` with its User Changelog
- `DESIGN.md` (Servers sidebar section)
- all 8 `Localizable.strings`

### Claude's Discretion
None stated in CONTEXT.md. Implicit discretion (not locked by the text above): the askpass IPC mechanism, the listing parser design, the progress-reporting technique, the file layout, the edit-cache watcher, and the test harness structure. Recommendations below.

### Deferred Ideas (OUT OF SCOPE)
None stated in CONTEXT.md. Items the context explicitly excludes: recursive remote search, remote thumbnails/hover preview, remote tags/compress/Trash/AirDrop/Show in Finder, paging/caching/FSEvents for remote listings, App Store (sandboxed) build support, ownership preservation.
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| SFTP-01 | Connect to an SSH server (Connect to Server accepts `sftp://`, `user@host`, ssh-config alias; Servers sidebar section; session restore) | ControlMaster lifecycle (`ssh -fNM`, `-O check/exit`), 86-byte ControlPath limit, URL canonicalisation, ssh-config Host extraction, `PaneSnapshot`/`existingAncestor` restore bug |
| SFTP-02 | Authentication (password, key passphrase, OTP, host-key trust, changed key refused, Keychain) | SSH_ASKPASS + `SSH_ASKPASS_REQUIRE=force`, prompt classification by text, host-key reply pitfall, Unix-socket IPC helper design |
| SFTP-03 | Browse remote folders like local ones (list/icon views, sorting, hidden files, symlinks, Quick Look, Open in Terminal) | `ls -la` format/TZ/locale findings, lazy symlink resolve with `cd`, readDirectory seam, local-only assumptions list |
| SFTP-04 | Transfers and drag (copy/move, recursive, collisions, 2-per-server queue, drag-out via NSFilePromiseProvider, rename/mkdir/delete) | `sftp -b -` batch semantics, `-P`/`-p` flag split, progress via polling or pty+`progress`, `FileDragSelection.normalized` isFileURL filter, `TransferControl`/`CollisionPrompt` seams |
| SFTP-05 | Edit remote files (fresh copy to cache, open in default app, upload on save with mtime conflict check, queued retry, quit warning) | Per-file cache folder + FSEvents debounce + stat rescan, mtime-from-`ls -la` resolution (minute), conflict decision as pure function |
</phase_requirements>

## Summary

The engine is feasible exactly as locked. Everything below was probed live against `/usr/bin/ssh` OpenSSH_10.3p1 (LibreSSL 3.3.6) on macOS 26.6.2 with a user-level throwaway `sshd` on a random port [VERIFIED: live probes this session, scratchpad t1.sh-t5.sh]. A user-level sshd runs without root (`UsePAM no`, `StrictModes no`, `-D -e -f <config>`), so the Testing decision is achievable. The three things that will bite the implementer hardest: (1) the ControlPath has an 86-byte ceiling (a normal temp-dir path plus `%C` does not fit, so use a short per-server name under `getconf DARWIN_USER_TEMP_DIR`), and `sftp` itself will NOT leave a persistent master, so the master must be started with `ssh -fNM`; (2) SSH_ASKPASS must classify the prompt by its text (`SSH_ASKPASS_PROMPT` is unset for host-key and passphrase prompts) and a wrong reply to the host-key prompt makes ssh loop forever; (3) `ls -la` over sftp has minute resolution, no `->` symlink target, client-side formatting in the client's timezone, and octal-escapes non-ASCII names unless the child runs with a UTF-8 `LC_ALL`.

On the Shark side, the browse seam is the existing injected `readDirectory` closure on `NavigationState`; a remote mode plugs in there. The highest-risk work is not the ssh part, it is the number of places that silently assume `isFileURL`: `FileDragSelection.normalized`, session restore (`existingAncestor`), the FSEvents watcher and disk-space reader in `DirectoryView`, recents, the clipboard, `TerminalOpener`, `FileOperationsService.transfer`, icon lookup and the context menu. These are listed with file:line below so the planner can give each its own task.

Some behaviours were NOT verified because the user declined the destructive/permission-changing probe script (t6): recursive `get -r -p` result modes/mtimes, remote `rm`/`rmdir`/`rename` edge cases with spaces and glob characters, `put` over an existing read-only file, and rate-limited transfer progress. These are tagged `[ASSUMED]` and listed as Wave 0 probes that the throwaway-sshd integration tests should settle in their first run.

**Primary recommendation:** Build a `SFTPService` (actor per server) that owns one `ssh -fNM` master (short ControlPath), runs every operation as `sftp -b - -o ControlPath=...` with `LC_ALL=en_US.UTF-8`, parses `ls -la` in pure, unit-tested code, and plugs into `NavigationState.readDirectory`; ship the Shark binary as its own askpass helper that talks to the app over a Unix-domain socket; make every `isFileURL` assumption an explicit task.

## Architectural Responsibility Map

| Capability | Primary Tier | Secondary Tier | Rationale |
|------------|-------------|----------------|-----------|
| Connection lifecycle (master start/check/exit, reconnect) | Services (`SFTPService` actor) | State (`NavigationState` error/reconnect UI state) | Process ownership and sockets are service concerns; state only holds status |
| Authentication prompts | Askpass helper process (Shark binary, prompt mode) | App UI (sheet), Keychain | ssh spawns the helper, helper must relay to the running app |
| Directory listing and parsing | Services (pure parser + runner) | State (`readDirectory` seam, `FileItem` mapping) | Parser is pure and unit-testable; state only consumes `[FileItem]` |
| Transfers (copy/move/queue/progress) | Services (`SFTPTransfer`) | State (`TransferControl`/`TransferOperation`, `pendingCollision`) | Reuse the existing transfer pipeline and Transfers UI |
| Drag-out (NSFilePromiseProvider) | Views (AppKit bridge) | Services (download to promised URL) | Drag sources live in the AppKit bridge layer |
| Edit cache and upload-on-save | Services (`RemoteEditSession`) | Quit handling in `AppDelegate` | Watcher plus conflict decision are service logic; quit warning is app lifecycle |
| Servers sidebar section | Views (`PlacesSidebarView`) | Services (saved servers store) | Rows mirror volume rows |
| Open in Terminal (remote) | Terminal (`PTYSession`/`TerminalOpener`) | Services (shell quoting) | Reuses embedded SwiftTerm |
| Compile-out for App Store | Package (`Sparkle` trait) | `#if Sparkle` in sources | Same switch as the updater, locked by CONTEXT |

## Standard Stack

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| `/usr/bin/ssh` | OpenSSH_10.3p1, LibreSSL 3.3.6 | ControlMaster, auth, askpass | Locked decision; ships with macOS [VERIFIED: `ssh -V` this session] |
| `/usr/bin/sftp` | OpenSSH_10.3p1 | `-b -` batch operations over the master | Locked decision [VERIFIED: live probes] |
| `/usr/sbin/ssh-keygen` | same | `-R <host>` hint, fingerprint | System tool [VERIFIED: used in probes] |
| Foundation `Process`, `Pipe` | system | Run the above | Existing `ProcessRunner` precedent in `Services/ProcessRunner.swift:9` |
| Security.framework Keychain | system | "Remember in Keychain" | Native, no dependency |
| SwiftTerm (already a dependency) | existing in `Package.swift` | Embedded terminal for Open in Terminal | Already used by `PTYSession` |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| `/usr/sbin/sshd` | OpenSSH_10.3p1 | Throwaway test server | Integration tests only, skipped when missing |
| `swift-testing`/XCTest (existing `SharkTests`) | existing | Unit + integration tests | Use the framework the neighbouring tests use |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| System `sftp -b -` | libssh2 / NIOSSH / Citadel | Locked out by CONTEXT (no new dependency); would also lose `~/.ssh/config` and agent support |
| Askpass over Unix socket | Askpass reading answer from a temp file | Socket gives a request/response and a cancel signal; a file races and leaves secrets on disk |

**Installation:** none. No external packages are added.

**Version verification:** `ssh -V` returned `OpenSSH_10.3p1, LibreSSL 3.3.6` [VERIFIED: live this session]. Minimum supported macOS 14 ships OpenSSH 9.x; the batch/askpass/ControlMaster behaviours used here are long-standing but were only probed on 10.3p1 `[ASSUMED]` for older versions.

## Package Legitimacy Audit

No external packages are installed in this phase. Package Legitimacy Gate: not applicable.

| Package | Registry | Age | Downloads | Source Repo | Verdict | Disposition |
|---------|----------|-----|-----------|-------------|---------|-------------|
| (none) | - | - | - | - | - | - |

**Packages removed due to [SLOP] verdict:** none
**Packages flagged as suspicious [SUS]:** none

## Architecture Patterns

### System Architecture Diagram

```
 Connect to Server sheet / sidebar Servers row / session restore
        |  (sftp://user@host:port/path | user@host | ssh-config alias)
        v
 ServerAddress parse  -->  canonical SFTP URL  (user@host:port, no trailing slash drift)
        |
        v
 SFTPService (actor, one per server key)
   |-- ensureMaster(): ssh -O check  --alive-->  reuse
   |        |                          --dead--->  ssh -fNM  (ControlPath short, ControlPersist=10m,
   |        |                                       ConnectTimeout/ServerAlive*, SSH_ASKPASS=Shark, FORCE)
   |        |                                         |
   |        |            ssh needs a secret/host-key  v
   |        |        +---------------------  Shark binary (askpass mode, argv[1]=prompt)
   |        |        |   classify prompt text -> connect to app Unix socket -> reply on stdout / exit!=0 to cancel
   |        |        v
   |        |   App: AskpassServer -> SwiftUI secure sheet / Trust-host-key sheet -> (optional Keychain)
   |        v
   |-- run(batch): sftp -b - -o ControlPath=... (LC_ALL=en_US.UTF-8), stdin = commands
   |        |
   |        +--> ls -la  --> LsParser (pure) --> [FileItem sftp://...] --> NavigationState.readDirectory seam
   |        +--> get/put -r -p  --> TransferQueue (max 2 / server) --> TransferControl + Transfers UI
   |        |                          progress: poll destination size (or pty + `progress`)
   |        +--> rename / mkdir / rm / rmdir  --> reload listing
   v
 Open file: get -> per-session cache folder -> NSWorkspace.open
   --> FSEvents on per-file folder (debounce + stat rescan) --> mtime conflict decision
   --> put  (fail => "Not uploaded" queue, retry on reconnect) ; quit warns if queue non-empty
 Drag-out: NSFilePromiseProvider --> get to promised URL ; in-app drops use an extra pasteboard type
 Open in Terminal: PTYSession runs  ssh -t host 'cd <path>; exec $SHELL -l'  (same ControlPath)
```

### Recommended Project Structure
```
Sources/Shark/
├── Services/SFTP/            # all wrapped in #if Sparkle (see Pitfall 12)
│   ├── SFTPService.swift     # actor per server: master lifecycle + run(batch)
│   ├── SFTPLocation.swift    # parse/canonicalise sftp:// URLs, alias handling
│   ├── LsParser.swift        # pure `ls -la` -> entries (unit tested)
│   ├── SSHConfigHosts.swift  # non-wildcard Host extraction (unit tested)
│   ├── SFTPTransfers.swift   # queue (2/server), progress, TransferControl glue
│   ├── RemoteEditCache.swift # cache folder, watcher, conflict decision (pure fn tested)
│   ├── SavedServers.swift    # recents + Servers sidebar store (no credentials)
│   └── Askpass/              # prompt classifier, IPC server, helper entry
├── Views/Sidebar/            # Servers section
└── Views/Navigation/         # extend ConnectToServerView
Tests/SharkTests/             # LsParserTests, SFTPLocationTests, SSHConfigHostsTests, EditConflictTests,
                              # AskpassClassifierTests, SFTPIntegrationTests (throwaway sshd)
```

### Pattern 1: Master per server, short ControlPath
**What:** Start the master explicitly; run each operation over it.
**When to use:** Always. `sftp` with `ControlMaster=auto` does NOT leave a persistent master: after the command the master it created exited rather than persisting [VERIFIED: t1.sh probe, `-O check` failed after the sftp-spawned master].
**Example:**
```bash
# start (persistent, backgrounded after auth)
ssh -fNM -F ~/.ssh/config \
  -o ControlPath=$TMPDIR_SHORT/<8-char-id> -o ControlPersist=10m \
  -o ConnectTimeout=15 -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
  [-p PORT] user@host </dev/null
ssh -O check -o ControlPath=... host        # alive?  rc 0 = yes
ssh -O exit  -o ControlPath=... host        # Disconnect
# operation
printf 'ls -la "/some dir"\n' | sftp -b - -o ControlPath=... [-P PORT] user@host
```
**Verified facts:**
- The ControlPath limit is 86 bytes: the socket path (104 bytes max for `sun_path`) must also hold a 17-character temp suffix ssh appends while binding. At 86 it worked; at 87 and above ssh failed [VERIFIED: t1.sh length sweep]. `%C` expansion (a 40-hex hash) therefore does not fit under a long base: the scratchpad base made it overflow [VERIFIED: path-length error observed this session].
- Use `getconf DARWIN_USER_TEMP_DIR` (short, e.g. `/var/folders/xx/yyyy/T/`) plus a short random id; assert `utf8.count <= 86` in code and unit-test the helper.
- `ssh -O check` returns non-zero on a dead socket; `ssh -O exit` removes the socket [VERIFIED: t1.sh].
- `sftp` uses `-P` for the port; `ssh` uses `-p`. In `sftp`, `-p` means preserve times/modes [VERIFIED: probes; documented in sftp(1)].

### Pattern 2: `sftp -b -` batch semantics
**What:** commands on stdin; output echoes `sftp> <cmd>` before each command's output; the batch aborts at the first failing command unless that command is prefixed with `-`.
**When to use:** every operation. Prefix best-effort commands (e.g. probing `cd` for symlinks) with `-`.
- `sftp` has no `stat`, `readlink`, or `ls -d`; `-n` has no effect [VERIFIED: probes]. Use `ls -la <dir>` for listings and `-cd <path>` to test whether a symlink targets a directory.
- Always run with `LC_ALL=en_US.UTF-8` in the child environment, otherwise non-ASCII names come back octal-escaped (`\303\251`) [VERIFIED: t3/t4 probes].

### Pattern 3: Askpass helper (Shark binary in prompt mode)
**What:** set `SSH_ASKPASS=<Shark binary>`, `SSH_ASKPASS_REQUIRE=force`, plus a marker env var (e.g. `SHARK_ASKPASS_SOCKET=<path>`); when launched with the marker, the process never creates an `NSApplication`: it reads `argv[1]` (the prompt), connects to the app over a Unix-domain socket, writes the reply to stdout and exits 0, or exits non-zero to cancel.
**Verified facts:**
- `SSH_ASKPASS_REQUIRE=force` makes ssh use the helper even with no tty/DISPLAY [VERIFIED: t2.sh].
- `argv[1]` carries the full prompt text. `SSH_ASKPASS_PROMPT` was unset for the host-key and passphrase prompts, so classify by text, not env [VERIFIED: askpass.log `PROMPT_ENV=[unset]`].
- Host-key prompt text contains `(yes/no` / `type 'yes'`; answering anything else (e.g. the passphrase) makes ssh re-prompt in a loop until the command timed out at 120 s [VERIFIED: that failure happened this session, cause confirmed by log].
- A non-zero exit from the helper cancels the connection (ssh fails, no loop) [VERIFIED: t2 flow; cancellation path probe was via exit code, `[ASSUMED]` that all prompt kinds behave identically].
- Changed host key with `StrictHostKeyChecking=ask`: ssh refuses (REMOTE HOST IDENTIFICATION HAS CHANGED) and prints the `ssh-keygen -R` line; connection fails rc != 0 [VERIFIED: t2.sh poisoned known_hosts case].
- Classifier categories (prompt text): host-key trust (`(yes/no`), passphrase (`Enter passphrase for key`), password (`...'s password:`), OTP / keyboard-interactive (anything else). Parse the fingerprint from the host-key prompt (`SHA256:...`) for the sheet.
**Launcher design:** SwiftUI `@main struct SharkApp: App` (`Sources/Shark/SharkApp.swift`) cannot skip NSApplication creation. Add a tiny `@main enum Launcher { static func main() { if askpass marker { runAskpass(); exit } ; SharkApp.main() } }` and remove `@main` from `SharkApp`. `[ASSUMED]` that `SharkApp.main()` is callable this way for an `App` type (standard SwiftUI pattern; verify in Wave 0).

### Pattern 4: Listing via one `ls -la`
- Format is client-side: `perms nlink owner group size Mon DD HH:MM name`; minute resolution; dates in the **client** timezone; no `->` target for symlinks; files older than ~6 months show the year instead of the time [VERIFIED: t3/t4 probes on 10.3p1].
- Parse right-to-left-aware: the name is everything after the 8th whitespace-delimited field, preserving internal spaces. Skip `.`/`..` and the `sftp> ls -la` echo line.
- Symlink: type char `l`; resolve directory-ness lazily with `-cd <path>` only when needed (open/navigate), not per entry.
- The server mtime recorded for the edit conflict check therefore has minute resolution: compare equal-at-minute as "unchanged", and also record size (see Pitfall 9).

### Pattern 5: Progress
- In batch mode (`-b -`) sftp prints no progress meter. Two options verified: (a) poll the destination file size (`stat`) during `get`, and the local source size during `put` is known up front; (b) run under a pty (a session-leader pty via `pty.fork`/`posix_openpt`) with a `progress` command in the batch, which makes the meter print [VERIFIED: ptytest.py, 12 s bounded]. `script -q /dev/null` fails without a controlling tty [VERIFIED: error observed].
- **Recommendation: polling** for downloads (simple, no pty), known-total for uploads using chunked completion events is not available, so show indeterminate-then-complete for uploads. Pty+meter is the upgrade if per-byte upload progress is required. Rate-limited probe (`-l`) results were not captured (t3 not fully run) `[ASSUMED]`.

### Anti-Patterns to Avoid
- **Per-operation `ssh` login:** always go through the master or every folder open pays a full handshake.
- **Reading `~/.ssh/config` yourself for connection options:** only extract `Host` names for the picker; let ssh resolve everything.
- **Letting `sftp` create the master:** it does not persist.
- **Answering askpass with a guess:** classify, never default.
- **Trusting `FileItem.url.path` for sftp URLs without canonicalisation:** see Pitfall 6.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| SSH protocol/auth | Own SFTP client | `/usr/bin/sftp` + ControlMaster | Locked; also honours agent, `~/.ssh/config`, ProxyJump, 2FA |
| Connection reuse | Own connection pool | ControlMaster/ControlPersist | OpenSSH does keepalive and reconnect |
| Prompt UI plumbing | Pipes/files for secrets | SSH_ASKPASS + Unix socket | Documented ssh mechanism |
| Secret storage | Plain-text files | Keychain (`SecItemAdd`) | Locked: nothing in plain text |
| Directory change detection (local cache folder) | Polling thread | Existing `FSEventsWatcher` + stat rescan | Already in repo (`Services/FSEventsWatcher.swift`) |
| Transfer UI | A second transfers panel | Existing `TransferControl`/`TransferOperation`/Transfers view | Locked: "existing Transfers UI" |
| Shell quoting for Open in Terminal | String concatenation | A single tested `shellQuote` (single-quote wrap, escape `'`) | Quote bugs are command-injection bugs |

**Key insight:** every hard sub-problem here is already solved by OpenSSH or by an existing Shark seam; the work is adapters plus honouring edge cases (path length, locale, prompt text, URL canonicalisation).

## Runtime State Inventory

Not a rename/refactor/migration phase. Stated for completeness:

| Category | Items Found | Action Required |
|----------|-------------|------------------|
| Stored data | New: saved servers list (UserDefaults/JSON), Keychain items (only if the user ticks Remember) | New code only; RecentServers must keep stripping credentials |
| Live service config | None | None |
| OS-registered state | `~/.ssh/known_hosts` entries written by ssh on Trust | None (ssh owns it) |
| Secrets/env vars | `SSH_ASKPASS*` set per child process only | Never export globally |
| Build artifacts | None | None |

## Common Pitfalls

### Pitfall 1: ControlPath too long
**What goes wrong:** ssh fails to bind the master socket ("path too long" / `unix_listener`).
**Why:** `sun_path` is 104 bytes and ssh appends a 17-char temp suffix, so the effective ceiling is 86 [VERIFIED: sweep].
**How to avoid:** short per-server id under `DARWIN_USER_TEMP_DIR`; assert length. **Warning signs:** works on one Mac, fails for users with a long `$TMPDIR`.

### Pitfall 2: Askpass answers the host-key prompt wrongly
**What goes wrong:** infinite re-prompt loop. **How to avoid:** classify on text first; cap prompts per connect attempt (e.g. 5) and kill the ssh process after.

### Pitfall 3: Non-UTF-8 locale gives octal-escaped names
**How to avoid:** set `LC_ALL=en_US.UTF-8` in the child env for every sftp call [VERIFIED].

### Pitfall 4: `ls -la` dates
**What goes wrong:** times appear shifted if the server and client differ; no seconds; no year for recent files. **How to avoid:** treat the date as client-TZ minute resolution, infer year (if month/day is in the future relative to now, use previous year), and treat times as approximate in conflict checks.

### Pitfall 5: Symlinks show no target
**How to avoid:** badge by type char; resolve lazily with `-cd`. Copying a link downloads its target (as `get` does), matching CONTEXT.

### Pitfall 6: Swift `URL` mangles sftp URLs
**What goes wrong:** `standardizedFileURL` is a no-op for non-file URLs; `deletingLastPathComponent` leaves a trailing slash so `==` and `Set` comparisons diverge; percent-encoding of spaces/unicode differs between builders [VERIFIED: swt/u.swift probe]. **How to avoid:** one `SFTPLocation` value type (user, host, port, absolute path) with a canonical `URL` builder via `URLComponents`; never compare raw URLs, compare `SFTPLocation`.

### Pitfall 7: Session restore walks the local filesystem
`existingAncestor` (`Sources/Shark/State/WorkspaceSnapshot.swift:3-13`) calls `FileManager.default.fileExists` on `u.path` and falls back to home, so a remote URL is silently replaced by the home folder:
```swift
public func existingAncestor(_ url: URL) -> URL {
    var u = url.standardizedFileURL
    ...
        if FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue {
```
[VERIFIED: read this session, lines 3-13]. Remote panes need a separate snapshot case, not this function.

### Pitfall 8: Local-only machinery runs on sftp URLs
See the Seam Inventory below: `FSEventsWatcher`, `DiskSpaceService`, recents, `NSWorkspace.icon(forFile:)`, `FolderSizeCalculator`, clipboard. Each either crashes, shows nonsense, or pollutes Recents.

### Pitfall 9: mtime conflict false negatives
Minute resolution means two edits in the same minute look identical. Record `(mtime-minute, size)` at open; flag a conflict if either differs; if equal, accept (document the residual risk). Offer Overwrite / Keep server copy as locked.

### Pitfall 10: Edit saves are atomic renames
Editors save via temp file + rename; a watcher on a single file path misses it. Watch the per-file cache **folder**, debounce (e.g. 400 ms), and re-stat the tracked file name after each event (FSEvents are recursive; the existing watcher filters to direct children, `Services/FSEventsWatcher.swift:30-33`, which suits a per-file folder).

### Pitfall 11: Quit with pending uploads
`AppDelegate` must veto/warn on `applicationShouldTerminate`; do not clear the cache before the user decides.

### Pitfall 12: Compile-out discipline
The whole SFTP surface must sit under `#if Sparkle` (the same trait that excludes Sparkle: `Package.swift:16-19`, `scripts/package.sh:29-30`), including the Servers sidebar section, the Connect to Server extension and the askpass `Launcher` branch. A missing `#if` breaks the App Store build only, so add a check: `swift build --disable-default-traits` in the verification step.

### Pitfall 13: Remote path quoting in sftp batch lines
Paths with spaces, quotes or glob characters (`*`, `?`, `[`) in `get`/`put`/`rm` commands: sftp does glob expansion on remote arguments. Quote with double quotes and escape `\` and `"`; escape glob characters with backslash. **Not verified live** (t6 declined) `[ASSUMED]`, Wave 0 probe against the throwaway sshd.

## Code Examples

### Seam: existing injectable listing (Source: repo)
```swift
// Sources/Shark/State/NavigationState.swift:355  [VERIFIED: read this session]
@ObservationIgnored private let readDirectory: @Sendable (URL, Bool, @escaping @Sendable ([FileItem], Int) async -> Void) async throws -> [FileItem]
...
init(initialURL: URL, readDirectory: @escaping @Sendable (URL, Bool) async throws -> [FileItem]) {
```
Use the second init in unit tests for fakes. The production init wraps `fileSystemService.contentsOfDirectory(at:showHidden:onBatch:)`; the remote mode needs a branch that dispatches on `url.scheme == "sftp"`.

### Seam: drag filter that drops sftp URLs
```swift
// Sources/Shark/Services/FileDragSelection.swift:11  [VERIFIED: read this session]
let unique = urls.filter(\.isFileURL).map(\.standardizedFileURL).filter { seen.insert($0).inserted }
```
Must accept sftp URLs (canonicalised with `SFTPLocation`, not `standardizedFileURL`); the descendant-dedup loop below it uses `.path` which is fine for sftp paths once canonical.

### Seam: transfer entry point
```swift
// Sources/Shark/Services/CollisionTransfer.swift:112  [VERIFIED: read this session]
public func transfer(items: [URL], to destinationDir: URL, mode: TransferMode, name: String? = nil,
                     purpose: TransferPurpose? = nil,
                     resolve: @escaping CollisionHandler, control: TransferControl? = nil) async -> TransferResult {
    let dir = destinationDir.standardizedFileURL
```
Local `FileManager`-based and Trash-based Replace; remote transfers need a parallel path that reuses `CollisionPrompt` (`CollisionTransfer.swift:29-38`: `incoming`, `existing`, `purpose`, `canMerge`, `mayRepeat`) and `TransferControl` (`FileCopier.swift`).

### ProcessRunner (to extend)
```swift
// Sources/Shark/Services/ProcessRunner.swift:9  [VERIFIED: grep this session]
static func run(_ executable: String, _ arguments: [String],
```
No environment or stdin parameters today; add both (default nil) so sftp batches and askpass env can be passed.

### Askpass classifier (pure, unit-testable)
```swift
enum AskpassKind: Equatable { case hostKey(fingerprint: String?), passphrase, password, otp }
func classify(_ prompt: String) -> AskpassKind {
    if prompt.contains("(yes/no") || prompt.contains("type 'yes'") { return .hostKey(fingerprint: fingerprint(in: prompt)) }
    if prompt.hasPrefix("Enter passphrase for") { return .passphrase }
    if prompt.hasSuffix("password: ") || prompt.hasSuffix("password:") { return .password }
    return .otp
}
```
`[ASSUMED]` exact prompt strings beyond the two verified host-key markers; confirm in the integration test by logging real prompts (Wave 0).

### Throwaway sshd (verified recipe)
```bash
ssh-keygen -q -t ed25519 -N '' -f $S/host_key
ssh-keygen -q -t ed25519 -N '' -f $S/client_key ; cp $S/client_key.pub $S/authorized_keys
cat > $S/sshd_config <<EOF
Port $PORT
ListenAddress 127.0.0.1
HostKey $S/host_key
AuthorizedKeysFile $S/authorized_keys
PidFile $S/sshd.pid
UsePAM no
StrictModes no
PasswordAuthentication no
Subsystem sftp internal-sftp
EOF
/usr/sbin/sshd -D -e -f $S/sshd_config &      # runs as the current user, no root
# readiness: poll a TCP connect to 127.0.0.1:$PORT
```
[VERIFIED: ran this session on macOS 26.6.2]. Pick the port by binding a socket to port 0 and closing it (small race, acceptable). Always `-F /dev/null -o IdentitiesOnly=yes -o UserKnownHostsFile=<tmp>` in tests so the developer's config never interferes.

## Seam Inventory: `isFileURL`/local-path assumptions the remote mode will hit

| Place | File:line | Issue | Action |
|-------|-----------|-------|--------|
| Drag selection filter | `Services/FileDragSelection.swift:11` | `.filter(\.isFileURL)` drops sftp URLs | Accept sftp scheme, canonicalise |
| Drag source | `Services/FileDragSource.swift:78-80` | builds file-URL pasteboard items | Add `NSFilePromiseProvider` path for remote items |
| Open URLs from outside | `SharkApp.swift:97` | `application(_:open:)` assumes file URLs | Optional: accept `sftp://` here to open a server |
| Restore | `State/WorkspaceSnapshot.swift:3-13` | `existingAncestor` home fallback | Separate remote snapshot variant |
| Watcher | `Views/Directory/DirectoryView.swift:~270` + `Services/FSEventsWatcher.swift` | FSEvents on a path that does not exist locally | Skip watcher for remote mode (locked: no FSEvents) |
| Disk space | `DiskSpaceService` call in `DirectoryView` | reads volume stats for a local path | Hide for remote |
| Recents | `RecentFoldersService`, `RecentItems` | would record sftp locations | Exclude remote |
| Clipboard | `Services/FileClipboardService.swift` | pasteboard file URLs | Remote copy needs an internal clipboard type |
| Terminal | `Terminal/TerminalOpener.swift`, `Terminal/PTYSession.swift` | `cd` into a local path | Remote branch: `ssh -t host 'cd <path>; exec $SHELL -l'` |
| Transfers | `Services/CollisionTransfer.swift:112-150` | local FileManager, Trash Replace | Parallel remote path (no Trash; permanent overwrite after prompt) |
| Icons | `NSWorkspace.icon(forFile:)` callers, `Models/FileItem.swift:75` (`showsThumbnail`) | file does not exist | Use `NSWorkspace.icon(for: UTType)` by extension |
| Folder size | `FolderSizeCalculator` | walks local FS | Disable remote |
| Quick Look | `Services/QuickLookCoordinator.swift` | previews a local URL | Download to temp cache first (<50 MB) |
| Context menu | `Views/Directory/DirectoryView.swift:521-806` | offers tags, compress, Trash, share etc. | Gate by `isRemote` |
| Navigation modes | `State/NavigationState.swift:245-296` | modes such as `showsRecents`, `showsAirDrop` | Add remote mode in the same style |
| Path input | `State/NavigationState.swift:673` (`commitPathInput`) | local path parsing | Parse remote paths relative to the server |
| Sidebar | `Views/Sidebar/PlacesSidebarView.swift:~411/613` (eject), `~530-545` (order) | volume-like rows | Servers section, reuse eject UI |

Line numbers above for rows marked `~` come from reading earlier in this session; the planner should re-open the line before editing. Rows with exact cites were re-read this session.

## State of the Art

| Old Approach | Current Approach | Impact |
|--------------|------------------|--------|
| SFTP libraries (libssh2) in apps | Shell out to system OpenSSH + ControlMaster | Inherits agent, `~/.ssh/config`, ProxyJump for free; costs process spawn per op |
| askpass via `DISPLAY` hack | `SSH_ASKPASS_REQUIRE=force` (OpenSSH 8.4+) | No tty/DISPLAY needed [VERIFIED live on 10.3p1] |

**Deprecated/outdated:** nothing relevant on macOS 14+; `sftp` legacy SCP-protocol behaviour is not used.

## Assumptions Log

| # | Claim | Section | Risk if Wrong |
|---|-------|---------|---------------|
| A1 | Recursive `get -r -p` preserves modes/mtimes as CONTEXT expects; ownership not kept | Transfers | Wrong "keeps modes" claim in docs |
| A2 | Remote `rm`/`rmdir`/`rename` behave correctly with spaces and glob characters when double-quoted and backslash-escaped | Pitfall 13 | Data loss on odd names; must be probed before shipping delete |
| A3 | `put` over an existing read-only remote file fails cleanly with a parseable error | Transfers | Poor error message |
| A4 | Rate-limited/large transfer progress via polling behaves as described | Progress | Progress bar inaccurate |
| A5 | `SharkApp.main()` can be called from a `Launcher` `@main` to avoid NSApplication in askpass mode | Pattern 3 | Need alternative (separate tiny helper executable in the bundle) |
| A6 | `NSFilePromiseProvider` + SwiftUI `dropDestination` interplay for in-app drops needs a custom pasteboard type | Transfers | Drag between panes of the same server may go through file promise unnecessarily |
| A7 | Behaviour matches on macOS 14/15 OpenSSH 9.x (only 10.3p1 probed) | Standard Stack | Option/format drift on older OS |
| A8 | Password/OTP prompt strings beyond host-key markers | Askpass | Misclassification; fallback to generic secure field is safe |
| A9 | Year inference rule for `ls -la` dates (older than ~6 months show year) | Pitfall 4 | Wrong mtime year on edge dates |
| A10 | Cancel via non-zero helper exit behaves identically for every prompt kind | Askpass | Possible re-prompt on some kinds |

## Open Questions (RESOLVED)

1. **Upload progress granularity**
   - Known: batch mode prints no meter; pty+`progress` works; polling suffices for downloads.
   - Unclear: whether indeterminate uploads are acceptable.
   - Recommendation: ship polling for downloads and indeterminate-until-done for uploads; revisit with pty if users complain.
   - **RESOLVED:** downloads show polled destination size; uploads are indeterminate until done (23-08, 23-11).
2. **Askpass helper vs separate executable**
   - Recommendation: try the `Launcher` approach first (A5); if it needs NSApplication, ship a minimal second executable in `Contents/MacOS`.
   - **RESOLVED:** same binary, prompt mode dispatched from the `Launcher` @main before NSApplication starts (23-03).
3. **Where saved servers live** (UserDefaults vs JSON next to `SessionStore`)
   - Recommendation: follow `SessionStore` precedent; no credentials.
   - **RESOLVED:** follow the `SessionStore`/`RecentServers` precedent, no credentials stored (23-02).

## Environment Availability

| Dependency | Required By | Available | Version | Fallback |
|------------|------------|-----------|---------|----------|
| `/usr/bin/ssh` | engine | yes | OpenSSH_10.3p1 | none (macOS ships it) |
| `/usr/bin/sftp` | engine | yes | OpenSSH_10.3p1 | none |
| `/usr/sbin/sshd` | integration tests | yes | OpenSSH_10.3p1 | tests skip when absent |
| Swift toolchain | build/test | yes | Swift 6 | none |

**Missing dependencies with no fallback:** none. **Missing with fallback:** none on this machine.

## Validation Architecture

### Test Framework
| Property | Value |
|----------|-------|
| Framework | The framework already used in `Tests/SharkTests` (run via SwiftPM) |
| Config file | `Package.swift` target `SharkTests` |
| Quick run command | `swift test --filter SFTP` (or `--filter LsParser` etc.) |
| Full suite command | `swift test` |

### Phase Requirements → Test Map
| Req ID | Behavior | Test Type | Automated Command | File Exists? |
|--------|----------|-----------|-------------------|-------------|
| SFTP-01 | URL/alias/`user@host` parsing, canonical URL, ControlPath length helper, ssh-config Host extraction | unit | `swift test --filter SFTPLocationTests` / `SSHConfigHostsTests` | Wave 0 |
| SFTP-01 | master start / `-O check` / reconnect after `-O exit` | integration (throwaway sshd) | `swift test --filter SFTPIntegrationTests` | Wave 0 |
| SFTP-02 | Askpass prompt classifier (host key, passphrase, password, OTP), fingerprint extraction | unit | `swift test --filter AskpassClassifierTests` | Wave 0 |
| SFTP-02 | Passphrase key connect via helper; changed-host-key refusal message | integration | `swift test --filter SFTPIntegrationTests` | Wave 0 |
| SFTP-03 | `ls -la` parsing: symlinks, spaces, unicode, odd dates, `.`/`..`, echo lines | unit | `swift test --filter LsParserTests` | Wave 0 |
| SFTP-03 | Listing through injected `readDirectory` seam | unit | `swift test --filter NavigationStateTests` | partial |
| SFTP-04 | Queue limit 2/server, collision decision, `get`/`put` round-trip, rename, mkdir, delete | integration | `swift test --filter SFTPIntegrationTests` | Wave 0 |
| SFTP-04 | `FileDragSelection.normalized` accepts sftp URLs | unit | `swift test --filter FileDragSelectionTests` | exists (extend) |
| SFTP-05 | Edit-conflict decision (pure function over recorded vs current mtime/size) | unit | `swift test --filter EditConflictTests` | Wave 0 |
| SFTP-05 | Save-to-upload via cache watcher; failed upload queued then retried | integration | `swift test --filter SFTPIntegrationTests` | Wave 0 |
| All | UI: sheets, Servers section, drag-out to Finder, Quick Look, light/dark | manual | run `bash scripts/run.sh` and exercise | manual-only: AppKit drag/askpass sheets cannot be driven headlessly |

### Sampling Rate
- **Per task commit:** the single relevant `--filter` suite.
- **Per wave merge:** `swift test`.
- **Phase gate:** `swift test` green plus `swift build --disable-default-traits` compiles (App Store build excludes SFTP).

### Wave 0 Gaps
- [ ] Test files listed above, a shared `ThrowawaySSHD` fixture (key generation, config, port pick, TCP-ready poll, teardown, skip if `/usr/sbin/sshd` missing).
- [ ] First-run probes to settle A1-A4 and A8 (recursive get modes/mtimes, quoting/glob, read-only overwrite, real prompt strings).

## Security Domain

### Applicable ASVS Categories

| ASVS Category | Applies | Standard Control |
|---------------|---------|-----------------|
| V2 Authentication | yes | Delegate to OpenSSH; secrets only via askpass sheet; Keychain for stored secrets |
| V3 Session Management | partial | ControlMaster socket in a private temp dir, `0700` |
| V4 Access Control | yes | Socket paths unguessable and owner-only; askpass IPC socket owner-only |
| V5 Input Validation | yes | Strict `SFTPLocation` parsing; `shellQuote` for the Terminal command; escape sftp batch arguments |
| V6 Cryptography | yes | Never hand-roll; OpenSSH and Keychain only |

### Known Threat Patterns for ssh/sftp-in-an-app

| Pattern | STRIDE | Standard Mitigation |
|---------|--------|---------------------|
| Command injection via host/path in `ssh -t host 'cd <path>...'` | Tampering | Treat host as argv element (never via shell); quote path with tested `shellQuote`; reject hosts starting with `-` (option injection) |
| sftp batch injection via crafted filenames (newline in name) | Tampering | Reject/escape newlines and control characters in any name placed on a batch line |
| Host key spoofing / MITM | Spoofing | `StrictHostKeyChecking=ask` behaviour, show SHA256 fingerprint, refuse changed keys |
| Secret leakage | Information disclosure | No plain-text storage; askpass over owner-only Unix socket; never log prompts' replies; RecentServers strips credentials (locked) |
| Askpass helper abuse by other local processes | Spoofing | Per-launch random socket path and token passed via env to children only |
| Stale credentials in the cache folder | Information disclosure | Per-session cache dir `0700`, cleared on quit |

## Project Constraints (from CLAUDE.md)

- Swift 6 / SwiftUI with AppKit bridges, macOS 14+; match existing style; do not add a dependency for something a few lines can do (`AGENTS.md` Rules).
- `swift build` / `swift test` must stay green; check UI in the running app via `bash scripts/run.sh` (a passing build is not proof a view works). Answer macOS privacy prompts yourself, do not script them.
- Add a unit test for any non-trivial logic.
- Help page: update `MouseHelp.zones` in the same change as any mouse/drag binding.
- Website: add/update entries in `website/src/data/features.ts`; run `npm run build` in `website/`; describe only implemented behaviour.
- CHANGELOG: entry (Added/Changed/Fixed) plus `### User Changelog` (3-5 plain-English highlights, 15-20 words each, no jargon). SFTP is a headline item.
- `DESIGN.md` updated when a measurement/spacing/interaction rule changes (Servers section).
- What's New sheet is updated only when tagging a release (not in this phase's feature commits).
- Add every new string to all 8 `Localizable.strings`.
- Commit one feature or fix at a time with conventional messages (`feat(sftp): ...`). Never commit secrets.
- User global: one Gradle version rule is not relevant here; Conventional commits, ask before destructive actions.
- Memory: listing name "Shark – File Manager" (no "Finder" in Apple metadata) is irrelevant to this phase but applies to any store copy.

## Sources

### Primary (HIGH confidence)
- Live probes this session against `/usr/bin/ssh`, `/usr/bin/sftp`, `/usr/sbin/sshd` OpenSSH_10.3p1 on macOS 26.6.2 (ControlPath limit, `-O check/exit`, batch semantics, askpass flow, `ls -la` format/locale/TZ, host-key changed message, pty progress, Swift URL behaviour).
- Repository source read this session: `Package.swift`, `scripts/package.sh`, `Sources/Shark/State/NavigationState.swift`, `State/WorkspaceSnapshot.swift`, `Services/FileDragSelection.swift`, `Services/CollisionTransfer.swift`, `Services/ProcessRunner.swift`, `Services/FSEventsWatcher.swift`, `Services/UpdateChecker.swift`, and the other files named in the Seam Inventory.
- `.planning/phases/23-network-connections-sftp/23-CONTEXT.md`, `.planning/REQUIREMENTS.md`, `.planning/config.json`.

### Secondary (MEDIUM confidence)
- Standard OpenSSH man-page behaviour (ssh(1), sftp(1), ssh_config(5), sshd_config(5)) recalled and cross-checked with the live probes where noted.

### Tertiary (LOW confidence)
- Items in the Assumptions Log (A1-A10): not probed or not documented-checked this session.

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH, locked and verified live.
- Architecture: MEDIUM-HIGH, seams read from source; Launcher/NSFilePromise details assumed.
- Pitfalls: HIGH for items marked VERIFIED, MEDIUM for quoting/glob (A2).

**Research date:** 2026-12-04
**Valid until:** 2027-01-03 (OpenSSH behaviour is stable; re-check if macOS bumps OpenSSH)
