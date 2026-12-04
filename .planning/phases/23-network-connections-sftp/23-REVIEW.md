---
phase: 23
reviewed: 2026-12-04T11:05:43Z
depth: standard
files_reviewed: 59
files_reviewed_list:
  - Sources/Shark/Launcher.swift
  - Sources/Shark/Models/FileItem.swift
  - Sources/Shark/Models/FileMetadata.swift
  - Sources/Shark/Services/CollisionTransfer.swift
  - Sources/Shark/Services/CommandPaletteService.swift
  - Sources/Shark/Services/FileClipboardService.swift
  - Sources/Shark/Services/FileDragSelection.swift
  - Sources/Shark/Services/HoverPreviewService.swift
  - Sources/Shark/Services/MetadataExtractor.swift
  - Sources/Shark/Services/ProcessRunner.swift
  - Sources/Shark/Services/QuickLookCoordinator.swift
  - Sources/Shark/Services/RecentItems.swift
  - Sources/Shark/Services/SFTP/Askpass/AskpassBroker.swift
  - Sources/Shark/Services/SFTP/Askpass/AskpassClassifier.swift
  - Sources/Shark/Services/SFTP/Askpass/AskpassIPC.swift
  - Sources/Shark/Services/SFTP/KeychainStore.swift
  - Sources/Shark/Services/SFTP/LsParser.swift
  - Sources/Shark/Services/SFTP/RemoteEditCache.swift
  - Sources/Shark/Services/SFTP/RemoteFailure.swift
  - Sources/Shark/Services/SFTP/SFTPConnections.swift
  - Sources/Shark/Services/SFTP/SFTPLocation.swift
  - Sources/Shark/Services/SFTP/SFTPService.swift
  - Sources/Shark/Services/SFTP/SFTPTransfers.swift
  - Sources/Shark/Services/SFTP/SSHConfigHosts.swift
  - Sources/Shark/Services/SFTP/SavedServers.swift
  - Sources/Shark/Services/ShortcutStore.swift
  - Sources/Shark/Services/SubfolderMenuBuilder.swift
  - Sources/Shark/Services/URL+AncestorChain.swift
  - Sources/Shark/SharkApp.swift
  - Sources/Shark/State/NavigationState.swift
  - Sources/Shark/State/WorkspaceSnapshot.swift
  - Sources/Shark/State/WorkspaceState.swift
  - Sources/Shark/State/WorkspaceTab.swift
  - Sources/Shark/Terminal/PTYSession.swift
  - Sources/Shark/Terminal/TerminalDrawerContainerView.swift
  - Sources/Shark/Terminal/TerminalMenuItems.swift
  - Sources/Shark/Views/ContentView.swift
  - Sources/Shark/Views/Directory/DetailsTableView.swift
  - Sources/Shark/Views/Directory/DirectoryStateViews.swift
  - Sources/Shark/Views/Directory/DirectoryView.swift
  - Sources/Shark/Views/Directory/FileDragSource.swift
  - Sources/Shark/Views/Directory/IconsGridView.swift
  - Sources/Shark/Views/Directory/MillerColumnsView.swift
  - Sources/Shark/Views/Directory/RemoteConnectionStateView.swift
  - Sources/Shark/Views/Directory/RemoteDrag.swift
  - Sources/Shark/Views/Directory/TransferStatusView.swift
  - Sources/Shark/Views/Help/HelpView.swift
  - Sources/Shark/Views/Inspector/InspectorPanelView.swift
  - Sources/Shark/Views/Navigation/AskpassSheets.swift
  - Sources/Shark/Views/Navigation/BottomPathBarView.swift
  - Sources/Shark/Views/Navigation/BreadcrumbBarView.swift
  - Sources/Shark/Views/Navigation/ConnectToServerView.swift
  - Sources/Shark/Views/Navigation/FinderChromeView.swift
  - Sources/Shark/Views/Operations/CollisionSheet.swift
  - Sources/Shark/Views/Operations/NewItemSheet.swift
  - Sources/Shark/Views/Sidebar/PlacesSidebarView.swift
  - Sources/Shark/Views/Sidebar/ServersSidebarSection.swift
  - Sources/Shark/Views/Workspace/DualPaneContainerView.swift
  - Sources/Shark/Views/Workspace/TabItemView.swift
findings:
  critical: 2
  warning: 14
  info: 7
  total: 23
status: issues_found
---

# Phase 23: Code Review Report

**Reviewed:** 2026-12-04T11:05:43Z
**Depth:** standard, with cross-file checks at the security-sensitive seams
**Files Reviewed:** 59 (`git diff --name-only b6c5062 HEAD -- Sources Package.swift`, without the Localizable.strings and stringsdict files; Package.swift did not change)
**Status:** issues_found

## Summary

I read all of the SFTP stack: SFTPService, SFTPTransfers, RemoteEditCache, Askpass IPC/Broker/Classifier, KeychainStore, SFTPLocation, LsParser, SFTPConnections and SavedServers. I also read the UI and state seams that call it: NavigationState, ContentView, SharkApp, RemoteDrag, FileDragSelection, QuickLookCoordinator, AskpassSheets and PTYSession, and checked them across files.

**Holds up well:**
- Command and argument injection are well defended. Batch lines reject CR, LF and NUL, and paths are double-quoted. The host and user validators reject a leading `-`, whitespace, control characters and `@:/[]`. The `ssh -t` remote command quotes the path with single-quote escaping. The askpass socket sits in a 0700 directory, is 0600 itself, and checks both a constant-time token and `getpeereid`. The registered attempt is authoritative, and secrets never reach argv or env.
- **`#if Sparkle` gating is correct.** `swift build --disable-default-traits` (the App Store variant) completes cleanly. Ungated symbols such as RemoteFailure, `TransferOperation.Kind`, the `EmbeddedTerminalRequest` fields and `FileItem.isRemote` are deliberately shared.

**Main risks:**
- Data loss on the server, in two places:
  - Replace deletes the server item before the upload (CR-01).
  - The edit-upload path truncates the server file in place, and the conflict and quit logic can then throw away the only good copy (CR-02).
- A real accept/O_NONBLOCK race in the askpass server that cancels sign-in prompts at random (WR-01).
- A broker queue that can hang ssh forever (WR-02).
- External `sftp://` drags that skip the T-23-30 known-server check (WR-03).
- Quit handling that ignores running uploads and leaves ControlMasters alive (WR-04).

The necessity reference (`necessity-review.md`) was not read for this review, so this report has no necessity classification and the `necessity:` count is left out.

## Critical Issues

### CR-01: Replace on a server deletes the existing item before the upload, so a failed or cancelled upload loses both copies

**File:** `Sources/Shark/Services/SFTP/SFTPTransfers.swift:384-388` (with `transferOne` at 447-456)
**Issue:**
- `replace` runs `SFTPService.remove(existing)` (permanent, with no Trash on a server) and only then `put`s the new item.
- If the upload then fails, the old item is already gone. Causes include a network drop, a full disk, permission denied, the user pressing Stop, or the app quitting.
- For a cancelled single file, `transferOne` then also `rm`s the half-written target. The server is left with nothing at that name.
- The local branch of the same function moves the old item to the Trash and restores it on failure. The remote branch has no equivalent.
**Fix:** Upload to a temporary sibling first, and swap only after it is complete. OpenSSH's `rename` uses posix-rename, which replaces the target atomically for files:
```swift
if let location = SFTPLocation(url: existing.url) {
    let temp = location.sibling(named: ".\(item.name).shark-\(UUID().uuidString.prefix(8))")
    do { try await put(item, into: directory, named: temp.name, run: run) }
    catch { try? await SFTPService.shared.remove(temp, isDirectory: item.isDirectory); throw error }
    if existing.isDirectory && !existing.isSymlink {
        try await SFTPService.shared.remove(location, isDirectory: true)   // folders: posix-rename will not replace a non-empty dir
    }
    try await SFTPService.shared.rename(temp, to: location)
    return
}
```

### CR-02: Saving an edit truncates the server file in place; a failed upload plus the conflict default plus the quit check loses the user's edit

**File:**
- `Sources/Shark/Services/SFTP/RemoteEditCache.swift:181-189`, `:212`
- `Sources/Shark/Services/SFTP/SFTPService.swift:242-245`
- `Sources/Shark/SharkApp.swift:95-106`

**Issue:** The steps below chain into data loss.
1. `sync` uploads with `put -r -p`, and OpenSSH opens the remote file with `O_TRUNC`. If the upload is interrupted (network drop, Stop on the row, server quota), the server file is left truncated.
2. The row offers Retry. The retry calls `serverState`, which now sees a size and mtime that differ from `entry.baseline`, so `EditConflict.isConflict` is true. The user is asked whether to overwrite the server. The prompt reads as if someone else changed the file, but Shark caused the change itself. The default button, "Keep Server Copy", sets `holdsEdit = true` and leaves the truncated file on the server.
3. `updatePending` counts only `uploading || notUploaded != nil`. A `holdsEdit` copy whose row was dropped (the Keep Server Copy path at 183-187) is not counted. At quit, `quitPrompt` therefore does not warn, and `RemoteEditCache.shared.clear()` deletes the session folder that holds the only intact copy of the user's work.

The same quit check also misses edits still in the 400 ms save debounce.
**Fix:**
- Upload edits to a temporary sibling, then `rename` it over the original (posix-rename is atomic), so the server copy is never partial.
- Record the server state that Shark itself produced (or reset `baseline` when Shark's own upload fails), so a retry does not report a false conflict.
- Count every entry that holds an unsent edit in the quit prompt:
```swift
pendingCount = entries.values.filter { $0.uploading || $0.notUploaded != nil || $0.holdsEdit || $0.debouncePending }.count
```
- In `clear()`, keep (or move to `~/Library/Application Support/Shark/Unsent Edits`) any entry with `holdsEdit`, rather than deleting it.

## Warnings

### WR-01: Accepted askpass sockets inherit O_NONBLOCK, so the first read can return EAGAIN and cancel the prompt

**File:** `Sources/Shark/Services/SFTP/Askpass/AskpassIPC.swift:114-121`, `:144-155`
**Issue:**
- The listen fd is set to `O_NONBLOCK`, and on macOS `accept()` copies that flag to the client fd. I confirmed this with a C test: the accepted fd reports `O_NONBLOCK=1`, and `read` returns -1 with errno 35 (EAGAIN) before the peer writes.
- `serve` then calls `readLine`. If the helper's JSON has not arrived yet, the read fails at once, the guard writes `.cancelled`, and ssh sees the prompt as cancelled. The result is that sign-in fails at random, depending on timing.
- The `SO_RCVTIMEO` 10 s timeout never applies to a non-blocking socket, so it is dead code.
**Fix:** Make the client blocking before reading:
```swift
_ = fcntl(client, F_SETFL, fcntl(client, F_GETFL) & ~O_NONBLOCK)
```
Add a test that connects, sleeps 50 ms, and then writes the request.

### WR-02: Broker waiters can be stranded forever, which hangs ssh

**File:** `Sources/Shark/Services/SFTP/Askpass/AskpassBroker.swift:129-145`
**Issue:**
- `resolveCurrent` resumes one waiter. If that waiter's attempt has been cancelled in the meantime (`attempts[model.attempt] == nil`), `present` returns `.cancel` at line 132 without setting `current` and without resuming the next waiter.
- Any further waiters stay suspended for good. Their helper processes, and the ssh processes behind them, block until the user quits.
**Fix:** Pass the baton on in the early-return path:
```swift
guard attempts[model.attempt] != nil else {
    if current == nil, !waiters.isEmpty { waiters.removeFirst().resume() }
    return .cancel
}
```

### WR-03: External `sftp://` URL drags bypass the T-23-30 known-server check; the file-URL fallback turns them into local moves

**File:**
- `Sources/Shark/Views/Directory/RemoteDrag.swift:45`
- `Sources/Shark/Services/FileDragSelection.swift` (`normalized` keeps sftp URLs)
- `Sources/Shark/Services/SFTP/SFTPLocation.swift:37-46`

**Issue:**
- Only the `org.shark.remote-item` import checks `SFTPConnections.shared.knows(server)`. The `ProxyRepresentation(exporting: { $0.url }, importing: { DroppedURL(url: $0) })` accepts any `public.url` from any app.
- Because `normalized` keeps sftp URLs, a crafted link dragged in from a browser or chat app reaches `SFTPTransfers`. That makes Shark connect to an arbitrary host, which is what T-23-30 is meant to prevent.
- A drop on the same server defaults to move/rename, so a link pointing at a known server can move files there without a check.
- `SFTPLocation.url` falls back to `URL(fileURLWithPath: path)` when `URLComponents` cannot build a URL. I verified that this happens for host `::1`, for user `a b`, and for a relative path. Such a location silently becomes a local file URL. Any code that then compares it with local URLs works on the Mac's disk.
**Fix:**
- In the proxy importer, apply the same `SFTPLocation(url:)` plus `knows(server)` guard as the remote-item importer, or drop non-file URLs from `normalized` unless they came from Shark's own type.
- Make `url` fail instead of falling back: bracket IPv6 hosts, reject invalid users and relative paths in `SFTPLocation.init`, and use `preconditionFailure` or an optional rather than `fileURLWithPath`.

### WR-04: Quit ignores running uploads and moves, cannot clean up cancelled downloads, and leaves ControlMasters running

**File:**
- `Sources/Shark/SharkApp.swift:94-108`
- `Sources/Shark/Services/SFTP/SFTPService.swift:82-89`

**Issue:**
- Only `RemoteEditCache.pendingCount` is checked. Plain uploads, server-side moves (copy then delete source) and relays that are running at quit get no warning and no cancellation. The process exits mid-`put`, leaving truncated server files, or mid-move, with a partly deleted source.
- `cancelDownloads()` only cancels Tasks. Their `catch` blocks, which remove partial files, run asynchronously after `.terminateNow` has already returned, so partial downloads stay on disk.
- `removeControlDirectory()` says "Quit and tests", but no production code calls it, and nothing sends `ssh -O exit` to the masters. Each master keeps an authenticated connection open for up to ControlPersist=10m after Shark quits. The control sockets and askpass socket stay in DARWIN_USER_TEMP_DIR.
**Fix:**
- Count `SFTPTransfers.shared.operations` that are running or queued in the quit prompt.
- On Quit Anyway, return `.terminateLater`, await cancellation and cleanup together with `ssh -O exit -S <socket>` for each master and `removeControlDirectory()`, then call `NSApp.reply(toApplicationShouldTerminate: true)`.

### WR-05: `fulfilPromise` deletes or overwrites a destination that may have existed before

**File:** `Sources/Shark/Services/SFTP/SFTPTransfers.swift:244-283` (removal at 266)
**Issue:**
- On any failure, `try? FileManager.default.removeItem(at: destination)` runs without checking whether Shark created that path. It deletes the destination even when the download never started, for example when the limiter is cancelled or `resolveSources` throws.
- `get` overwrites an existing local file.
- Today's callers (the file promise, the `.fetching` staging and Quick Look) usually pass fresh paths. Because this is a shared public entry point, though, a later caller that passes a user path will delete user data.
**Fix:**
- Assert or check `!FileManager.default.fileExists(atPath: destination.path)` before starting.
- Remove the destination on failure only if it did not exist at entry.

### WR-06: Cancelled or failed relay uploads, and folder uploads, leave partial items on the target server

**File:** `Sources/Shark/Services/SFTP/SFTPTransfers.swift:498-504`, `:447-456`
**Issue:**
- `relay` cleans up the local staging folder but not the half-written target on the destination server.
- `transferOne` removes only cancelled single files. Failed uploads (not cancelled) and folders are left partial and look like complete items with the right name.
**Fix:** Use the same temp-name-then-rename scheme as CR-01, so a partial item never takes the final name. At minimum, remove the target on any error when it did not exist before the transfer.

### WR-07: Action popover New File and Duplicate run against the local disk on a remote pane

**File:**
- `Sources/Shark/Views/ContentView.swift:669-681`
- `Sources/Shark/State/NavigationState.swift:1309-1320`
- `Sources/Shark/Services/FileOperationsService.swift:143`, `:188`

**Issue:**
- The popover shows "New File" and "Duplicate (⌘D)" on remote panes.
- `duplicateSelected` passes `sftp://` URLs to `FileOperationsService.duplicate`, and `createFile(named:at:)` uses `url.path`. Both work on the Mac's filesystem at a path that mirrors the server path, such as `/home/user/...` or `/var/www/...`. The result is either a confusing error or a file created or copied on the local disk where the user did not intend.
**Fix:** Hide or disable these items when `navigationState.isRemote`, and guard `duplicateSelected` and the new-file path with `guard !isRemote` (or route them to SFTP equivalents).

### WR-08: Port 22 and no port are treated as different servers

**File:** `Sources/Shark/Services/SFTP/SFTPLocation.swift:43` (and `SFTPAddress.parseURL`, `SFTPServer` equality)
**Issue:**
- `url` drops port 22, so `SFTPServer(port: 22)` and `SFTPServer(port: nil)` produce the same URL but compare unequal.
- A server saved from Connect to Server as `sftp://host:22` does not match the pane opened from the URL. This affects the sidebar highlight, `knows(server)`, the Keychain label (`askpassLabel`), `SFTPTransfers.key` limits, and same-server move detection. The last one makes a move go through a download-and-upload relay instead of a rename.
**Fix:** Normalise the port when constructing the server (`port: port == 22 ? nil : port`), so equality, hashing and labels agree.

### WR-09: Keychain `deleteAll` removes passphrases that belong to other servers

**File:** `Sources/Shark/Services/SFTP/KeychainStore.swift:61-67`
**Issue:**
- `account.hasSuffix("@" + label)` also matches longer labels that end with the same text. Removing the alias server `host:22` deletes passphrases saved for `user@host:22`. In general, `x@label` matches any account whose label ends in `@label`.
- The user silently loses credentials for servers they kept.
**Fix:** Parse the account into its `passphrase:<key>@<label>` parts and compare the whole label for equality, or store the label as a separate Keychain attribute (`kSecAttrLabel`/`kSecAttrGeneric`) and query on it exactly.

### WR-10: Backslash escaping is wrong for non-glob sftp commands

**File:** `Sources/Shark/Services/SFTP/SFTPService.swift:15-19`
**Issue:**
- `quote` turns `\` into `\\` for every command. OpenSSH's `makeargv` keeps `\\` inside double quotes, which suits glob commands, where it becomes a literal backslash after unescaping. Non-glob commands such as `rename`, `mkdir`, `rm`, `rmdir` and `ln` get the doubled backslash literally.
- A file named `a\b` can be listed but not renamed or deleted. Worse, `rename` to a new name containing `\` creates `a\\b`.
**Fix:** Make `quote` take the command kind. Escape `\` only for glob-expanding commands (`get`, `put`, `ls`), and escape only `"` for the others. Add round-trip tests against a real sftp server for names containing `\`, `"`, `*` and `?`.

### WR-11: The `rename` doc says it never replaces, but OpenSSH uses posix-rename, which does

**File:** `Sources/Shark/Services/SFTP/SFTPService.swift:253-257`
**Issue:**
- When the server supports the `posix-rename@openssh.com` extension, which OpenSSH servers do, `sftp`'s `rename` replaces an existing file at the target.
- Callers rely on this doc comment: `commitRemoteRename` and same-server moves check collisions against a listing taken earlier. A file created between that listing and the rename is silently overwritten.
**Fix:**
- Correct the comment.
- For moves, check right before the rename with `ls -d`, or use `ln`-then-`rm` (a hard link fails with EEXIST) where atomic no-replace matters.

### WR-12: Quick Look's 50 MB limit is checked on the symlink entry, not its target

**File:** `Sources/Shark/Services/QuickLookCoordinator.swift:155-157`
**Issue:**
- `RemotePreviewDecision.decide` compares `entry.fileSize`, which for a symlink is the size of the link itself (a few bytes).
- `fulfilPromise` then fetches with `get -r`, which follows the link. A link to a multi-GB file or to a directory tree is downloaded in full just to show a preview.
**Fix:** For `entry.isSymlink`, `stat` the target (an `ls -ld` of the resolved path) before deciding, and refuse directories.

### WR-13: ⌘⌫ in a rename or filter field on a remote pane opens Delete Permanently instead of editing text

**File:** `Sources/Shark/SharkApp.swift:400-406`
**Issue:**
- The local Move to Trash branch forwards the key to a first-responder text editor. The remote "Delete Permanently…" branch does not. While the user is typing in an inline rename or the filter field on a server, ⌘⌫ (delete to the beginning of the line) opens the permanent-delete alert for the selected files.
- The alert's default is Cancel, so the risk is limited, but one wrong Return deletes server files for good.
**Fix:** Apply the same "first responder is an NSText, so forward the key" check to the remote branch.

### WR-14: Concurrent opens of one remote file race on the shared `.fetching` staging path, and a save made during a fetch is overwritten

**File:** `Sources/Shark/Services/SFTP/RemoteEditCache.swift:80-101`
**Issue:**
- Two opens of the same location share `entry.folder/.fetching`. The second removes the first's staging file while the first is still downloading, and one of the two `moveItem` calls fails.
- If the user saves the already-open copy while a re-fetch is running, `removeItem(at: entry.file)` followed by `moveItem` replaces the save with the server bytes, and `baseline` and `synced` are reset, so no conflict is detected.
**Fix:**
- Keep a per-entry `fetching: Task<Void, Error>?` and await it on re-entry rather than starting a second fetch.
- Before replacing `entry.file`, compare `localState(entry.file)` with `entry.synced`. If they differ, keep the local file and stop.

## Info

### IN-01: A Keychain secret the server rejects is never deleted

**File:** `Sources/Shark/Services/SFTP/Askpass/AskpassBroker.swift:88-100`
**Issue:** A secret that the server rejects stays in the Keychain, so every later connect first tries a known-bad password, which can count toward fail2ban lockouts.
**Fix:** Delete it when the attempt fails after a saved secret was used.

### IN-02: The sheet binding setter can cancel the next prompt

**File:** `Sources/Shark/Views/Navigation/AskpassSheets.swift` (sheet `isPresented`/item binding setter)
**Issue:** The setter calls `resolveCurrent(.cancel)` when SwiftUI writes nil. If the dismissal write arrives after a button has already resolved the prompt and the next waiter has become `current`, it cancels the new prompt. I could not reproduce this.
**Fix:** Have the setter compare the prompt's ID with the model it was presenting before resolving.

### IN-03: Fallback `ssh -t` in the embedded terminal has no SSH_AUTH_SOCK

**File:** `Sources/Shark/Terminal/PTYSession.swift`
**Issue:** SwiftTerm starts the process with a minimal environment, so agent-held keys are not offered when the terminal runs ssh outside the ControlMaster.
**Fix:** Pass SSH_AUTH_SOCK (and nothing secret) through to the child environment.

### IN-04: LsParser returns names with sftp's escaping still applied

**File:** `Sources/Shark/Services/SFTP/LsParser.swift`
**Issue:** sftp's `ls -l` passes names through `mprintf`/`strvisx`, which escapes non-printable characters. Those entries are listed under the escaped text, so later operations on them fail with "No such file".
**Fix:** Unescape `\ooo` sequences, or use `ls -1` with a separate long listing to obtain the raw names.

### IN-05: "Keep Server Copy" keeps reopening the stale local copy

**File:** `Sources/Shark/Services/SFTP/RemoteEditCache.swift:84`, `:181-187`
**Issue:** After Keep Server Copy, `holdsEdit = true` makes `open` launch the local copy without fetching, so the user never sees the server version they chose to keep.
**Fix:** On Keep Server Copy, either re-fetch the server file or label the choice "Keep my copy locally".

### IN-06: `cancelAll` polls rather than awaiting the operations

**File:** `Sources/Shark/Services/SFTP/SFTPTransfers.swift:105-109`
**Issue:** It loops with sleeps until `operations` is empty. This is fragile, and if an operation never finishes it never returns.
**Fix:** Await the tasks with a task group, plus a deadline.

### IN-07: A keyboard-interactive prompt can imitate the host-key sheet

**File:** `Sources/Shark/Services/SFTP/Askpass/AskpassClassifier.swift`
**Issue:** Prompt text is classified by matching strings. During a keyboard-interactive login, a malicious server can send text that looks like a host-key fingerprint question and gets the host-key sheet. The sheet's default is Cancel and the answer only goes to that server, so the impact is limited to confusing the user.
**Fix:** Treat a host-key classification as valid only when no authentication is in progress for that attempt, or show which server is asking prominently.

---

_Reviewed: 2026-12-04T11:05:43Z_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_
