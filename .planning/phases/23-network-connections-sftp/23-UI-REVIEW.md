# Phase 23 — UI Review

**Audited:** 2026-12-04
**Baseline:** 23-UI-SPEC.md (approved) plus DESIGN.md
**Screenshots:** not captured (code-only audit by request; the app needs a live server and privacy prompts)
**Interaction captures:** off (code-derived findings only; nothing below was observed in a running app)

---

## Pillar Scores

| Pillar | Score | Key Finding |
|--------|-------|-------------|
| 1. Copywriting | 3/4 | Nearly every spec string is present verbatim. The Go-menu item bypasses L10n, and the quit alert has an unspecified second variant. |
| 2. Visuals | 3/4 | Servers row, state views and sheets match the spec anatomy. The Transfers failed row has an extra Dismiss button. |
| 3. Color | 3/4 | Accent and red/orange are used as declared. The server row's accent "inside" dot is dimmed by `opacity(0.7)`, which the spec does not mention. |
| 4. Typography | 3/4 | The 11/12/13/15 sizes are respected. The selected Servers row uses `.medium`, a third weight. |
| 5. Spacing | 3/4 | The sheet widths and paddings match. The row icon-to-label gap is 10 pt, not the 6 pt the spec declares. |
| 6. Experience Design | 3/4 | State coverage is strong. The quit alert for running transfers contradicts the spec. |

**Overall: 18/24**

No pillar is at 1 and no BLOCKER was found by code reading. These are WARNINGs.

---

## Top Fixes

1. **WARNING: quit alert fires for running downloads.** `RemoteEditCache.quitPrompt` (`Services/SFTP/RemoteEditCache.swift:~322`) returns "Quit while transfers are running?" when `pending == 0 && transfers > 0`. UI-SPEC section 10 says quit with only running downloads cancels them silently, and that only pending uploads raise the alert. A user quitting during a download gets a prompt the contract forbids. Either drop the branch or amend the spec; that is a product decision.
2. **WARNING: Go-menu item hard-codes its label.** `SharkApp.swift:593` uses `Button("Disconnect from Server")`. The spec requires labels from `ShortcutStore.label(for:)`, never hard-coded. If the user rebinds or localizes the command, the menu label drifts from Settings › Shortcuts. The same file already hard-codes "Connect to Server…", so this may be the existing convention. Check it against the other menu items before changing it.
3. **WARNING: Transfers failed row adds a "Dismiss" button.** `TransferStatusView.swift` (failed branch) shows Retry plus Dismiss. The spec lists Failed with Retry only; Not uploaded has Retry, Show Copy and Discard. Keep it if you want the row removable, but add it to the spec table so the two agree.
4. **Minor: Servers row label weight.** `ServersSidebarSection.swift` sets `.medium` on selection. This is probably the same as volume rows, but the spec's two-weight budget does not list it. Confirm it matches `PlacesSidebarView`.
5. **Minor: spec correction needed.** Spec "Spacing" says the sidebar icon-to-label gap is 6 pt. The code uses `HStack(spacing: 10)` on the Servers row and on the volume rows (`PlacesSidebarView.swift:312`). The Servers row matches the existing rows, so the spec number is wrong. Fix the spec or DESIGN.md.
6. **Minor: existing loading string uses three dots.** `DirectoryStateViews.swift:167` has "Loading folder contents..." with three periods. The remote path uses the `…` character (`DirectoryView.swift:352`), so the two loading texts differ.

---

## Detailed Findings

### Pillar 1: Copywriting (3/4)
- Present and matching the spec: all state titles and bodies (`RemoteConnectionStateView.swift`), credential and host-key sheet text, alert titles and bodies, "Replacing a file on the server can't be undone." (`CollisionSheet.swift:47`), "Press Space to preview" (Miller, `DirectoryView.swift:481`), the 50 MB message (`QuickLookCoordinator.swift:49`), and "Reading folder from the server…" and "Reconnecting…" (`DirectoryView.swift:1094-1096`).
- Deviation, deliberate and sound: Connection Refused uses `%@` with `String(port)` instead of `%d`, so the port doesn't print as "2,222". The spec says `%d`.
- The extra "Quit while transfers are running?" string and the "Dismiss" button are not in the spec copy table.
- The Go-menu label is hard-coded (see fix 2).

### Pillar 2: Visuals (3/4)
- The state view mirrors `DirectoryErrorStateView`: 44 pt light symbol at 0.6 opacity, 15 pt semibold title, 320 pt body, small bordered and prominent buttons, a 150 ms fade that respects Reduce Motion, and an announcement on appear.
- Host Key Changed has no Reconnect, a red filled shield, and a monospaced command box. This is correct.
- The Servers row is 32 pt tall with a 22 pt icon slot and a fixed 20 pt trailing slot. Connecting shows a mini spinner, Connected shows eject, and Failed shows an orange triangle. All match.
- Icon-only buttons carry accessibility labels (eject says "Disconnect", Remove has a hint).
- The server icon is 17 pt; confirm it matches the volume-row glyph size.

### Pillar 3: Color (3/4)
- Only system colors are used: `.red`, `.orange`, `.secondary`, `.quaternary` and `Color.accentColor`. There is no hex.
- Destructive buttons use `hasDestructiveAction` with Cancel or the safe choice first.
- The host-key sheet's Cancel is the default and Trust and Connect has no key equivalent, as specified.
- The `tint` used for state symbols is `.secondary.opacity(0.6)`, red or orange. Accent is not used on state icons, as required.
- The not-uploaded count text is secondary and only the glyph is orange, as specified.

### Pillar 4: Typography (3/4)
- All new views use 11, 12, 13 and 15 pt, and fingerprints, commands and ssh output are 11 pt monospaced and left-to-right.
- The selected Servers row uses `.medium` (see fix 4).
- The Transfers title stays at 12 pt medium, which the spec accepts as inherited.
- `.monospacedDigit()` was not found on the transfer detail or count text, and the spec asks for it on changing numbers. This is a small gap.

### Pillar 5: Spacing (3/4)
- Sheet paddings and widths are 16 pt padding with 480 pt (Connect to Server), 420 pt (credentials) and 440 pt (host key), and the 24 pt icon-to-text gap matches.
- The suggestion list is 176 pt tall with 24 pt rows.
- State views use 12 pt stack spacing, with an extra 4 pt above the buttons and 10 pt between buttons. These are not on the declared scale but are close to it.
- The row gap is 10 pt against the spec's 6 pt (see fix 5).

### Pillar 6: Experience Design (3/4)
- All 13 connection states are implemented, with a Cancel on Connecting, a 200 ms delay and details behind a disclosure limited to 5 lines.
- The credential sheet queues prompts, cancels on dismiss, clears its secret on disappear, hides Remember for verification codes, and caps its attempts.
- The host-key fingerprint falls back to the full verbatim prompt when parsing fails.
- Inspector hides tags and similar rows for `sftp` URLs.
- The disconnect and delete alerts make Cancel the default, as specified. The Keep Server Copy and Quit Anyway paths exist.
- The quit alert for running downloads is a contract violation (fix 1).
- Visual and interaction behavior was not run, so focus ring, hover, the 150 ms fade and VoiceOver output are unverified.

---

## Files Audited
Views: `Directory/RemoteConnectionStateView.swift`, `Directory/TransferStatusView.swift`, `Directory/DirectoryView.swift` (status line, loading, Miller, delete menu), `Directory/DirectoryStateViews.swift`, `Navigation/AskpassSheets.swift`, `Navigation/ConnectToServerView.swift`, `Sidebar/ServersSidebarSection.swift`, `Sidebar/PlacesSidebarView.swift` (row metrics), `Operations/CollisionSheet.swift`, `Inspector/InspectorPanelView.swift` (grep only).
Supporting: `SharkApp.swift`, `State/NavigationState.swift` (delete alert), `Services/SFTP/SFTPConnections.swift`, `Services/SFTP/RemoteEditCache.swift`, `Services/QuickLookCoordinator.swift`.
Not read in full: `ContentView`, `IconsGridView`, `DetailsTableView`, `BreadcrumbBarView`, `TabItemView`, `RemoteDrag`, `HelpView`.
