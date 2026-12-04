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
