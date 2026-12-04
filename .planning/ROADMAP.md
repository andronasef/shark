# Roadmap: Shark

## Milestones

- ✅ **v1.0 Dolphin Core** — Phases 1–6 (recorded complete 2026-10-13); `milestones/v1.0-ROADMAP.md`.
- ✅ **v2.0 Finder Look, QTTabBar Power** — Phases 7–11 (recorded complete 2026-10-20); `milestones/v2.0-ROADMAP.md`.
- 🚧 **v2.1 Everyday Mac Workflows** — Phases 12–22 (20–22 consolidated from original 17 and 20–31) (started 2026-11-06).

## v2.1 — Everyday Mac Workflows

## Overview

Deliver the three authorized groups as native, safe daily workflows. Group 1 establishes collision handling and real virtual search locations before tags. Group 2 builds familiar Mac workflows on those foundations. Group 3 completes Quick Actions, grouping, Smart Folders, AirDrop, Print and Services. v2.1 is an internal GSD identity, not the public app version. No release, tag, deployment or submission is requested.

Every phase includes its meaningful tests, native UI inspection, Help/catalog/changelog updates and changed DESIGN rules; those obligations are not deferred to a final polish phase. Separate feature/fix commits remain required when a phase contains more than one capability. Phase-specific public-API research occurs before planning where needed. All requirements map exactly once; shared safety/verification rules apply throughout. Audit → complete → cleanup follows verified completion of all phases.

## Phases

### Group 1 — everyday essentials

- [x] **Phase 12: Honest Sidebar and System Boundaries** — Remove fake tags and explain system Open/Save limits. (completed 2026-11-08)
- [x] **Phase 13: Safe Shared Collision Choices** — Replace, Keep Both, Skip, Stop and folder Merge across file-operation entry points.
- [x] **Phase 14: Safe Archive Extraction** — Extract with staging, collision choices and native fallback.
- [x] **Phase 15: Trash Recovery and Empty Trash** — Persistent Put Back and confirmed Finder-mediated emptying.
- [x] **Phase 16: Extension Change Warnings** — Protect file-type changes across rename entry points.
- [~] **Phase 17: iCloud Availability and Actions** — merged into Phase 20.
- [x] **Phase 18: Scoped Live Search Locations** — Spotlight, unindexed-volume fallback, history and real result actions.
- [x] **Phase 19: Real Finder Tags** — Edit, display, sort and search actual Finder tags.

### Group 2 and 3 — consolidated into three phases (2026-11-29)

- [x] **Phase 20: Navigation, Places and Cloud** — iCloud (was 17), Recents and configurable places (20), spring-loaded navigation (23), Connect to Server (25), plus Phase 19's live recheck.
- [x] **Phase 21: File Operations, Info and Quick Actions** — Transfer progress and controls (21), aliases and symlinks (22), Get Info and batch metadata (24), Quick Actions (26).
- [x] **Phase 22: Views, Search and System Integration** — Group By (27), Smart Folders (28), direct AirDrop (29), Print (30), Services (31).
- [ ] **Phase 23: Network Connections: SFTP**

## Phase Details

### Phase 12: Honest Sidebar and System Boundaries

**Goal**: Users see only functional tag navigation and understand where macOS retains its own dialogs.
**Depends on**: Nothing (first phase of this milestone; v2.0 is recorded complete)
**Requirements**: HON-01, HON-02
**Success Criteria** (what must be TRUE):
  1. Sidebar color-name filters and inert All Tags are absent, including keyboard-focus stops, until actual tags are implemented in Phase 19.
  2. Help, welcome/onboarding and website FAQ plainly say that other applications' Open/Save dialogs remain the system interface.
  3. Existing sidebar favorites, locations, folder tree and keyboard navigation still work, and no public feature claim implies real tags have shipped.

**Plans**: 1/1 plans complete
Plans:
- [x] 12-01-PLAN.md — Remove false tag navigation and clarify the system Open/Save boundary, with native and responsive website verification.

**UI hint**: yes

### Phase 13: Safe Shared Collision Choices

**Goal**: Users can resolve conflicting file names consistently without silent loss of originals.
**Depends on**: Phase 12
**Requirements**: COLL-01, COLL-02, COLL-03, COLL-04
**Success Criteria** (what must be TRUE):
  1. Copy, move, paste and drag/drop conflicts show both items' preview, size and modified date with Replace, Keep Both, Skip, Stop and compatible Apply to all.
  2. Replace sends the existing destination to Trash and undo restores it; errors and Stop preserve originals and completed work remains undoable.
  3. Keep Both produces extension-preserving numeric suffixes while Duplicate still creates "copy" names.
  4. Folder Merge recursively handles child conflicts through the same choices without following directory symlinks into unsafe recursion.

**Plans**: TBD
**UI hint**: yes

### Phase 14: Safe Archive Extraction

**Goal**: Users can unpack supported archives beside their source with predictable, safe results.
**Depends on**: Phase 13
**Requirements**: EXTRACT-01, EXTRACT-02, EXTRACT-03
**Success Criteria** (what must be TRUE):
  1. Extract puts one top-level item directly beside its archive or several in an archive-named folder, asking the shared collision questions when necessary.
  2. Double-click keeps the default-app behavior; unsupported formats offer Archive Utility rather than a misleading success or format claim.
  3. Extraction stays responsive and reports progress/errors; malicious path/link fixtures cannot write outside allowed output, and failed/cancelled staging is cleaned safely.

**Plans**: TBD
**UI hint**: yes

### Phase 15: Trash Recovery and Empty Trash

**Goal**: Users can recover Shark-trashed items across launches and intentionally ask macOS to empty Trash.
**Depends on**: Phase 13, Phase 14
**Requirements**: TRASH-01, TRASH-02, TRASH-03
**Success Criteria** (what must be TRUE):
  1. After relaunch, Put Back restores tracked items to their original locations, asks collision choices and handles stale records without losing files.
  2. Untracked items offer Show in Finder; the interface does not pretend Shark can recover unknown original locations.
  3. Empty Trash confirms irreversibility, delegates to Finder and offers Show Trash in Finder on Automation denial; applicable distribution permissions/review notes explain the route honestly.

**Plans**: TBD
**UI hint**: yes

### Phase 16: Extension Change Warnings

**Goal**: Users cannot accidentally change a file's type during rename without choosing the extension change.
**Depends on**: Phase 15
**Requirements**: EXT-01
**Success Criteria** (what must be TRUE):
  1. Inline and other rename entry points ask Keep the existing extension / Use the new extension before changing or removing it.
  2. Normal stem renames, folders and dotfiles behave sensibly, and extensions remain visible in directory views.

**Plans**: TBD
**UI hint**: yes

### Phase 17: iCloud Availability and Actions

**Merged into Phase 20** (2026-11-29). Requirements CLOUD-01 and CLOUD-02 are delivered there.

### Phase 18: Scoped Live Search Locations

**Goal**: Users can find files beyond the current folder and act on live results as a navigation location.
**Depends on**: Phase 17
**Requirements**: SEARCH-01, SEARCH-02, SEARCH-03, SEARCH-04
**Success Criteria** (what must be TRUE):
  1. Cmd-F preserves immediate This Folder filtering and exposes scope/Name only choices; Option-Cmd-F selects This Mac.
  2. Deep Spotlight search streams live uncapped name/content results with Searching state, best-match default and usable ordinary sort controls, without stale-query flashes.
  3. Results show original locations; Back/Escape return to the originating folder, and file actions/Quick Look target real URLs while paste/create destinations remain explicit.
  4. Subfolders on unindexed volumes offers cancellable name-only walking with honest progress and contents limitations.

**Plans**: TBD
**UI hint**: yes

### Phase 19: Real Finder Tags

**Goal**: Users can organize files with the same tags Finder reads and writes.
**Depends on**: Phase 18
**Requirements**: TAG-01, TAG-02, TAG-03
**Success Criteria** (what must be TRUE):
  1. Context-menu color dots/custom Tags and inspector edits change real Finder metadata for one or several selected files.
  2. Standard/used sidebar tags perform actual Spotlight tag searches rather than filtering names.
  3. Tag dots appear in all four views in the agreed positions, with three-dot/+N overflow and accessible labels; optional sortable Tags column starts off.

**Plans**: TBD
**UI hint**: yes

### Phase 20: Navigation, Places and Cloud

**Goal**: Users can start from useful places, reach nested destinations, connect to servers and understand cloud file state.
**Depends on**: Phase 18, Phase 19
**Requirements**: CLOUD-01, CLOUD-02, PLACE-01, PLACE-02, PLACE-03, SPRING-01, SPRING-02, SERVER-01, SERVER-02
**Merged from original phases**: 17, 20, 23, 25 (consolidated 2026-11-29 so planning artifacts are one set per phase; features are still committed one at a time)
**Success Criteria** (what must be TRUE, grouped by original phase):
  - *iCloud Availability and Actions*
    1. Cloud-only, downloading, uploading, errors and shared-item badges reflect available public metadata; synchronized files have no unnecessary status icon.
    2. Eligible context-menu items provide Download Now / Remove Download and opening a cloud-only item requests download before opening.
    3. Available progress and errors are clear without invented values; unavailable account/provider validation is recorded as such.
  - *Recents and Configurable Places*
    1. Recents shows Spotlight files used in the past 30 days, newest first, with working result actions rather than opening Home.
    2. Applications, Desktop, Documents, Downloads, available iCloud Drive, Network and Recents have useful default entries and independent hide/show settings.
    3. Favorites, mounted-volume eject and folder tree still work; AirDrop is a sharing action and no longer a fake browsable directory.
  - *Spring-loaded Navigation*
    1. Drag-hover over folders, tabs or path segments opens after the system delay; Space opens the active target immediately.
    2. Leaving or ending a drag cancels pending opening, system preferences are respected and drops continue to resolve into the intended destination.
  - *Connect to Server*
    1. Go > Connect to Server opens a native address/recent-server window, validates supported smb/afp/nfs URLs and hands the connection to macOS.
    2. Mounted servers appear in the existing volume sidebar; invalid/unsupported addresses get clear errors.
    3. Recent addresses survive relaunch without persisted passwords or other embedded credentials.

**Plans**: TBD
**UI hint**: yes
  - *Carried over*: Phase 19's interactive paths (right-click Tags menu, Tags… alert, Inspector Tags row, sidebar tag search, Tags column, dots in all four views) are exercised in the running app and fixed if broken.

### Phase 21: File Operations, Info and Quick Actions

**Goal**: Users can control long transfers, create links, edit file metadata and run image/PDF quick actions.
**Depends on**: Phase 20
**Requirements**: TRANSFER-01, TRANSFER-02, LINK-01, LINK-02, INFO-01, INFO-02, QUICK-01, QUICK-02, QUICK-03
**Merged from original phases**: 21, 22, 24, 26 (consolidated 2026-11-29 so planning artifacts are one set per phase; features are still committed one at a time)
**Success Criteria** (what must be TRUE, grouped by original phase):
  - *Transfer Progress and Controls*
    1. A copy lasting about two seconds shows speed/time remaining in the status bar and opens an operation list when clicked.
    2. Pause/Resume and Cancel work while browsing stays responsive.
    3. Cancel removes incomplete output while preserving sources, old destinations and completed work, including when collision choices or merges occurred.
  - *Aliases and Symbolic Links*
    1. Make Alias creates a real macOS alias beside its original using safe "name alias" naming.
    2. Holding Option reveals Make Symbolic Link; the resulting symlink points to the original without modifying it, including when reference names collide.
  - *Get Info and Batch Metadata*
    1. Single-item Get Info edits Comments/Locked, chooses Open with and confirms an accurate system Change All action.
    2. Multi-item Get Info shows count, total size and kinds and applies tags/Open with to the selection with accurate per-item failures.
    3. Existing inspector metadata, checksums and file actions remain available without misleading app-association claims.
  - *Quick Actions*
    1. Rotate and Convert Image operate on applicable image selections using native facilities and preserve originals for derived output with safe collision naming.
    2. Create PDF produces a usable document from supported selections in predictable order without silently replacing existing output.
    3. Markup works through a public native surface or an explicitly labeled Preview handoff; unsupported selections do not get inert or misleading commands.

**Plans**: TBD
**UI hint**: yes

### Phase 22: Views, Search and System Integration

**Goal**: Users can group listings, save live searches, and use AirDrop, Print and macOS Services on selected files.
**Depends on**: Phase 21
**Requirements**: GROUP-01, GROUP-02, SMART-01, SMART-02, AIR-01, PRINT-01, PRINT-02, SERVICE-01, SERVICE-02
**Merged from original phases**: 27, 28, 29, 30, 31 (consolidated 2026-11-29 so planning artifacts are one set per phase; features are still committed one at a time)
**Success Criteria** (what must be TRUE, grouped by original phase):
  - *Group By Kind and Date*
    1. Kind/Date grouping displays useful stable headers in list and icon views; None restores normal ordering and within-group sorting works.
    2. Keyboard range selection and file actions follow visible order across group boundaries and mode changes.
    3. Grouping large directories remains responsive without invalidating selected file identities.
  - *Smart Folders*
    1. Saving a deep search preserves its name, query, scope and Name only state and provides a persistent sidebar entry that reopens live results after relaunch.
    2. Renaming/removing a Smart Folder affects only its definition; matching files remain untouched.
    3. Missing search roots and empty results have clear states; Help accurately describes Shark persistence without unimplemented Finder interoperability claims.
  - *Direct AirDrop Sharing*
    1. AirDrop is available directly for eligible selected files and opens normal macOS receiver selection through NSSharingService.
    2. Unavailable service/selection states are honest and do not launch Finder as a fake browsable AirDrop folder.
  - *Print Selected Documents*
    1. Cmd-P and a discoverable menu item print supported selections through native facilities or an accurately labeled system-app handoff.
    2. Unsupported files receive clear behavior, while text editors/terminal or other active responders do not accidentally trigger file printing.
  - *Native macOS Services*
    1. The real system Services menu receives selected file URLs through the responder chain/pasteboard and can invoke applicable installed Services.
    2. Availability tracks selection/focus without breaking copy, ordinary text selection or keyboard behavior; unavailable local Services verification is reported honestly.

**Plans**: none recorded. Implemented and reviewed directly (75f0092 Group By, 96d6f55 group-aware keyboard/marquee, 453c21b Smart Folders, 3ec4d56 AirDrop/Print/Services, e3c22ba/7449e0d AirDrop page) and shipped in 1.0.0-alpha.5–7. Marked complete 2026-12-04 from source inspection, not a fresh verification run.
**UI hint**: yes

## Progress

| Phase | Milestone | Plans Complete | Status | Completed |
|-------|-----------|----------------|--------|-----------|
| 12. Honest Sidebar and System Boundaries | v2.1 | 1/1 | Complete    | 2026-11-08 |
| 13. Safe Shared Collision Choices | v2.1 | 0/TBD | Not started | - |
| 14. Safe Archive Extraction | v2.1 | 0/TBD | Not started | - |
| 15. Trash Recovery and Empty Trash | v2.1 | 0/TBD | Not started | - |
| 16. Extension Change Warnings | v2.1 | 0/TBD | Not started | - |
| 17. iCloud Availability and Actions | v2.1 | - | Merged into Phase 20 | - |
| 18. Scoped Live Search Locations | v2.1 | 1/1 | Complete | 2026-11-15 |
| 19. Real Finder Tags | v2.1 | 1/1 | Complete (live recheck pending, carried to 20) | 2026-11-29 |
| 20. Navigation, Places and Cloud | v2.1 | 0/TBD | Not started | - |
| 21. File Operations, Info and Quick Actions | v2.1 | 0/TBD | Not started | - |
| 22. Views, Search and System Integration | v2.1 | - | Complete (built outside phase flow; shipped alpha.5–7) | 2026-12-02 |

## Completion Gate

After every phase passes, run the autonomous milestone lifecycle: audit all 47 requirements and cross-feature integrations; resolve or explicitly report gaps; complete/archive only genuinely verified work; cleanup only under the workflow's applicable approval rules. No public release actions. Full Swift build/test, website build, native UI checks and desktop/mobile features-page checks are required evidence, with system/account/human limits recorded rather than fabricated.

### Phase 23: Network Connections: SFTP

**Goal**: Users can open an SFTP server in a tab or split pane, move files both ways and edit remote files in their usual apps, using their existing SSH setup. Last feature before 1.1.0 (GitHub #1).
**Depends on**: Phase 22
**Requirements**: SFTP-01, SFTP-02, SFTP-03, SFTP-04, SFTP-05
**Engine**: system OpenSSH (`/usr/bin/sftp`, `ssh`), no new dependency; DMG/Homebrew builds only, App Store build hides SFTP.
**Success Criteria**:
  1. `sftp://user@host/path` or an ~/.ssh/config alias connects with the user's keys/agent/config; first-connect host keys and passwords are asked natively; a changed host key is refused with an explanation.
  2. One pane shows a remote folder, the other a local one; listing, sorting, navigation, path bar and tabs work, and every open/refresh reflects the server's current contents.
  3. Drag and copy/paste transfer files and folders both directions with progress, cancel and Replace/Keep Both/Skip; remote rename, new folder and confirmed permanent delete work.
  4. Double-clicking a remote file opens a fresh copy in its default app; each save there uploads back without prompts; failures are reported.
  5. Recent servers persist without secrets; disconnect, dropped connections and auth failures are clear and recoverable; App Store build shows no SFTP entry points.
  6. PRODUCT.md, Help (MouseHelp.zones if mouse bindings change), features catalog, CHANGELOG and all 8 Localizable.strings are updated; swift test passes; verified against a real local sshd.

**Plans**: 12/15 plans executed
Plans:
- [x] 23-01-PLAN.md — SFTP service layer and a remote folder listed in a pane against a throwaway local sshd, plus the Wave 0 probes.
- [x] 23-02-PLAN.md — Connect to Server for sftp addresses, saved servers without secrets, ssh-config suggestions and remote session restore.
- [x] 23-03-PLAN.md — Native ssh prompts: askpass over a token-checked socket, credential and host-key sheets, Keychain secrets.
- [x] 23-04-PLAN.md — Remote pane connection states, failure classification, Reconnect and silent reconnect.
- [x] 23-05-PLAN.md — Remote navigation: Back/Forward/Up, symlinked folders, server-rooted path bar, ⌘L, tab and window titles.
- [x] 23-06-PLAN.md — Open in Terminal over ssh, and local-only machinery (FSEvents, free space, thumbnails, hover previews) off for servers.
- [x] 23-07-PLAN.md — Read-only remote Inspector, folder-only search, and menus that show only actions that work on a server.
- [x] 23-08-PLAN.md — Copy/Cut/Paste transfers both ways with progress, cancel, two-per-server limit, collisions and Retry.
- [x] 23-09-PLAN.md — Remote rename, New Folder and confirmed permanent delete.
- [x] 23-10-PLAN.md — Drag and drop to, from and within servers, including drag out to Finder.
- [x] 23-11-PLAN.md — Open remote files in their default app, upload every save, conflict prompt, unsent changes and quit warning.
- [x] 23-12-PLAN.md — Quick Look for remote files with the 50 MB limit and cancel.
- [ ] 23-13-PLAN.md — Servers sidebar section and Go › Disconnect from Server.
- [ ] 23-14-PLAN.md — Plurals and every new string in all 8 languages, with catalog completeness tests.
- [ ] 23-15-PLAN.md — Website catalog, PRODUCT/DESIGN/CHANGELOG, UI-SPEC backstops, App Store exclusion check and end-of-phase manual checks.
**UI hint**: yes
