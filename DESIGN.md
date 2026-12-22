# Shark Design System & Fidelity Specifications (DESIGN.md)

This document establishes the official design tokens, materials, interaction models, and fidelity standards for Shark, achieving parity with Apple macOS Finder while integrating the productivity powers of QTTabBar and Windows File Explorer.

The Astro marketing website has its own responsive layout and web material rules in [`website/DESIGN.md`](website/DESIGN.md); this document continues to govern the native macOS application.

---

Open With menu rows show the application’s original-color native icon at 16 × 16 pt beside its name.

## 1. Visual Hierarchy & Spatial Grid

Shark strictly adheres to macOS Human Interface Guidelines (HIG) with an 8pt-based spatial layout grid:

- **Window Sizing**:
  - Minimum window size: `800 × 520` pt.
  - Default initial window size: `1080 × 720` pt.
- **Sidebar**:
  - Minimum width: `170` pt.
  - Ideal width: `210` pt.
  - Maximum width: `280` pt.
  - Row height: `32` pt, with `14` pt labels and `22` pt icon slots.
  - Inset panel: `20` pt continuous corners, `6` pt horizontal inset, adaptive material with a subtle blue-to-neutral outline.
  - Section headings: `12` pt semibold in a full-width `26` pt hit area, with `14` pt top spacing, hover feedback, and a separate keyboard focus outline.
  - Hover: each row uses its own `onHover` and normal hit-testing. The sidebar scroll view ignores the top safe area and adds the toolbar inset as top padding (`9` pt plus the inset read from its geometry), so rows are drawn and hit-tested in one place. macOS 27 applied a scroll view's safe-area inset when drawing but not when hit-testing, which put both a row low (GitHub #2, #6).
  - Expansion, keyboard focus, and folder selection are independent. Headings support Space/Return and Left/Right; Up/Down moves focus among visible sidebar controls. Collapsing moves child focus to the heading and retains folder selection. Expansion is persisted; Reduce Motion disables the 180 ms transition.
  - Sidebar folder navigation and exact-match selection follow the active pane. Favorites containing the current folder show a subtle dot instead of a selected fill.
  - Favorites are persistent, user-selected folder shortcuts. Add/reorder insertion targets are distinct from folder destinations; internal shortcut drags cannot move files. Removal leaves folders intact. Unavailable targets retain their labels and offer relocation.
  - Spring loading: holding a drag over a folder, sidebar place, tree row, path segment or tab opens it after the macOS spring-loading delay (default 0.5 s, or off if the system turns it off). Space opens immediately; leaving or releasing cancels. Tabs accept no file drops.
  - Dragging over a collapsed section temporarily expands it after 600 ms; leaving or ending the drag restores temporary state. A successful drop onto Favorites persists expansion.
  - **Sidebar style option**: choose between Places (Finder-style Favorites and Locations) and Folder Tree (Windows File Explorer-style collapsible folder hierarchy) in Settings › Browsing › Sidebar. The tree lazily loads subfolders on demand, auto-reveals parent folders for the active location, supports full keyboard navigation (arrows, Return, Space), drag-and-drop file moves/copies, and item context menus. AirDrop and Trash sit directly under the tree rows in the Folders section, which are not folders in the tree. Up and Down arrows move only through controls that are actually shown, and the sidebar has no placeholder controls.
  - Mounted ejectable, external, and network volume roots offer a localized Eject context action and a trailing `20` pt eject button (12 pt `eject`, a mini spinner while it runs) in both sidebar styles. Disable the action while it runs; panes on a disk that was unmounted, by Shark or anything else, go to the home folder and forget it in Back and Forward; refresh on mount/unmount notifications and report macOS failures without force-unmounting. Startup and internal system volumes have no Eject action.
- **Pro Tab Strip**:
  - Height: `34` pt, with `28` pt tab capsules, `12` pt labels, and `20` pt close-button slots.
  - Open/close motion: `200ms` ease-out, subtle `0.96` scale and fade, with animated width redistribution. Reduce Motion disables movement.
  - Pinned tab width: `40` pt (fixed).
  - Unpinned tabs share the entire available width equally, with a `120` pt minimum and horizontal scrolling when needed. Centered text labels omit folder icons; the circular add button stays at the trailing edge.
- **Status Bar**:
  - Height: `22` pt.
  - Standard font: `11pt` monospaced digits.
  - Optional shortcut tips use secondary 11 pt text in spare status-bar space. Each folder visit has a 10% chance; selecting an item or starting an operation dismisses the tip for that visit. Hide the whole tip when space is insufficient. Settings › General disables tips (on by default). The catalog has 93 reminders, with translated titles and hints in all eight languages. Tips specific to Photo Viewer or a menu name their context; optional mouse tips respect the corresponding Mouse setting.
- **Toolbar Path Bar**:
  - Located beside Back/Forward in a `28` pt glass capsule, showing the active pane’s path. Navigation and Location share one native toolbar item with an `8` pt gap, keeping their order and placement together during launch and window restoration.
  - Ancestors support navigation and subfolder menus; `⌘L` edits the path.
  - When the path does not fit, the breadcrumbs stay scrolled to the trailing end so the current folder is always visible.
  - The capsule starts directly beside Navigation and fills all remaining toolbar width (minimum `160` pt), so long paths stay readable. Toolbar items do not stretch on their own, so its width is the detail-column width minus a fixed allowance for the other items (`otherToolbarItemsWidth = 768` pt in `ContentView.swift`); add `collapsedSidebarInset = 116` pt when the sidebar is hidden (traffic lights join the toolbar row); retune both when toolbar items change. Breadcrumb separators are 7 pt medium chevrons in the tertiary label colour; only the current segment is emphasised (semibold on a neutral capsule, no tinted icon). One menu chevron per segment and a neutral current-folder highlight keep the path compact.
  - Path segment labels truncate in the middle at 180 pt in the header and bottom bar; hover exposes the full path. Cascading folder-menu titles cap at 40 characters with a middle ellipsis, retaining the final 15 characters; tooltips preserve the full path.
  - Segment spacing: `2` pt with `8pt` chevron indicators.
- **Inspector Panel**:
  - Width: `280` pt.
  - Thumbnail preview box: `140 × 140` pt.

---

## 2. Liquid Glass Materials & Translucency

Shark delivers native macOS translucency with desktop wallpaper bleed-through across primary chrome surfaces:

| Surface | NSVisualEffectView Material | Blending Mode | Purpose |
|---|---|---|---|
| Window Backdrop | `.underWindowBackground` | `.behindWindow` | Wallpaper bleed-through behind directory panes |
| Sidebar | `.sidebar` | `.behindWindow` | Native macOS sidebar translucency |
| Unified Toolbar & Tab Strip | `.headerView` | `.withinWindow` | Vibrancy matching Safari & Finder top chrome |
| Path Bar & Status Bar | `.headerView` | `.withinWindow` | Grounded translucent base bars |
| Command Palette & Popovers | `.popover` | `.withinWindow` | Floating translucent glass cards with specular highlight |

### Native toolbar and tab chrome (macOS 26+)

- `FinderChromeView.swift` applies SwiftUI `glassEffect(_:in:)` to custom capsule groups and `GlassEffectContainer` to adjacent tab-strip surfaces. Native toolbar shared backgrounds are hidden for those items to avoid duplicate glass.
- Controls are 28 pt high, with 9 pt captions below; the four view modes share one capsule with an adaptive selection highlight. Search uses a 200 pt wide capsule.
- The translucency preference, Reduce Transparency, and increased contrast select semantic opaque fills for this custom chrome. macOS 14/15 use thin material instead of native glass.
- Back, Forward, and Up share a glass navigation capsule; Split and Terminal have matching glass toolbar buttons with active-state highlights. Existing shortcuts and menu actions remain available. Tab Groups are also available by right-clicking the add button.
- The legacy material table above describes the remaining visual-effect wrappers; those are vibrancy, distinct from native Liquid Glass.

### Themes

- `Services/Themes.swift` holds `SharkTheme` (hex colors: accent, sidebar gradient, content, chrome, pane header, selection, text, secondary text, separator; optional alternate List row, by default the content with 5% of the text color; optional translucency 0.2–1) and `ThemeStore`. Shark (System) is the default and changes nothing.
- With a theme set, its flat colors replace the material and glass fills on the sidebar, content, toolbar capsules, status and path bars; the window appearance follows the theme's light/dark mode. See-through themes put a behind-window blur under the content colors at the chosen alpha.
- Settings › Themes › Folder color: one of the nine bundled folder colors (default blue), or Match Accent Color, which takes the bundled color nearest in hue to the theme's accent, or to the Mac's without a theme. Custom folder icons keep their own.
- Known limits: List view's native table selection keeps the system highlight; popovers, sheets and alerts stay system-colored.
- Listing text uses `.foregroundStyle(.primary)` / `.secondary`, never `.foregroundColor`, so it takes the theme's text colors; selections use `ThemeStore.shared.selection`.

### Specular Strokes & Separators
- Separator line: `Color(nsColor: .separatorColor)` with `0.5pt` thickness.
- Glass edge highlight: White stroke at `0.12` opacity (Dark Mode) or `0.4` opacity (Light Mode).
- Drop shadow: `Color.black.opacity(0.25)`, radius: `18`, y: `10`.

---

## 3. Typography & Micro-copy

Shark uses the macOS San Francisco system font family with tabular figures where numbers change dynamically:

| Role | Font Style | Weight | Usage |
|---|---|---|---|
| Window/Folder Title | `.system(size: 13)` | `.semibold` | Active folder name in navigation bar |
| Tab Titles | `.system(size: 12)` | `.regular` / `.medium` (active) | Tab strip items |
| List Filenames | `.system(size: 13)` | `.regular` | DetailsTableView item titles |
| Metadata Details | `.system(size: 11, design: .monospaced)` | `.regular` | File sizes, dates, permissions |
| Micro Labels | `.system(size: 9)` | `.regular` | Toolbar action captions (Path, View, Group, etc.) |
| Inspector Section Headers | `.system(size: 11, weight: .bold)` | `.bold` | "General Info", "Permissions" |

---

## 4. View Modes (Finder Parity)

- **Per-folder memory**: view mode, sort field and direction, icon size and Group By are remembered per folder and applied whenever a pane's folder changes. Only user changes are saved, never virtual places (Search, tags, Recents, AirDrop). A folder without an entry uses the defaults (View › Use as Defaults). Column view keeps the settings of the folder it was opened on while you browse its columns.
- **Split panes**: any pane splits right (`⌘D`) or down (`⌥⇧⌘D`) as often as the panes keep at least `200 × 160` pt; a new pane shares its row or column equally, and the `8` pt-wide line between two panes drags to resize them; F3 still opens or closes a second pane, `⌥⌘W` closes the active pane (focus moves to the pane before) and F6 moves to the next. A split pane gets a header: accent dot and folder name, then Split Right, Split Down and Close buttons; the active header fills with the accent at `14%`. The active pane draws a `2` pt accent border with a `6` pt accent glow (`55%`); the others a `0.5` pt separator line. A single pane has no header. The layout and active pane are restored with the session.

1. **Icons View (⌘1)**:
   - Flexible grid with variable zoom (48pt to 192pt) via `⌘+` / `⌘-` / `⌘0` or `⌘-scroll`.
   - Two-line centered filename with middle truncation.
   - Desktop-grade drag-and-drop with spring hover opening.
   - Metrics (`IconGridGeometry`): `20` pt padding, `20` pt column and `24` pt row spacing; a cell is `max(icon + 28, 104)` pt wide and `icon + 38` pt tall, in columns at least `max(icon + 28, 96)` pt wide. Cells, the rename editor width and the rubber-band estimate all read these values.
   - Group By (Kind, Date Modified) keeps one lazy grid: each group is a section with a full-width `13` pt semibold secondary header, `18` pt tall with `24` pt below it, and starts on its own row. Up and Down move by row inside a group, keep the column, and cross into the next or previous group's nearest row.
2. **List View (⌘2)**:
   - High-performance `NSTableView` backing for 100,000+ files.
   - Column sorting by Name, Date Modified, Size, Kind, and POSIX Permissions. Every column but Name can be hidden from the header's context menu.
   - Double-clicking anywhere on a row, in any column, opens it.
   - Optional asynchronous folder size calculation.
   - Folders open in place: a `10` pt semibold secondary chevron in a `14 × 18` pt hit area before the icon turns `90°` when open; each level indents `16` pt. → opens, ← closes or moves to the parent folder's row. Open folders close when the pane leaves the folder or the view.
6. **Mosaic View (⌘6)**:
   - Justified rows (`MosaicLayout.rows`), `4` pt spacing and margin, target row height `1.5 ×` the icon size slider (`72`–`288` pt). Full rows scale down to fill the width exactly; the last row keeps the target height. Shapes are capped between `1:4` and `4:1`; items without a picture are square.
   - The selected tile gets a `3` pt accent border and a `12%` accent wash.
5. **Disk Usage View (⌘5)**:
   - Squarified treemap (`Treemap.layout`) of the folder's items by size, under a `28` pt header with the total (`13` pt semibold) and a small spinner with "Measuring N folders…" (`11` pt secondary) while folders are sized.
   - Tiles have `3` pt corners, `1` pt gaps, a kind color gradient and a `0.5` pt dark edge; the selected tile gets a `2.5` pt accent border. Name (`11` pt semibold) and size (`10` pt) in white show when a tile is wider than `56` and taller than `30` pt. Tiles move into place over `0.25` s ease-out as sizes arrive.
3. **Miller Columns View (⌘3)**:
   - Horizontally cascading directory columns with 240pt default column width.
   - Auto-scrolling to trailing column on directory descent.
   - Leaf file preview column with large icon, quick actions (Quick Look, Open), and metadata table.
   - Full keyboard navigation (← / → switches column, ↑ / ↓ moves selection).
4. **Gallery View (⌘4)**:
   - Expansive central preview area with Quick Look integration.
   - Bottom thumbnail carousel with smooth scrolling.

---

## 5. QTTabBar & Windows Explorer Ergonomics

- **Pro Tab Strip**:
  - Middle-click to close tab.
  - Double-click empty tab strip area to open new tab (`⌘T`).
  - Pinning (`⌘P`), Tab Locking, and Tab Tint colors (Red, Orange, Yellow, Green, Blue, Purple, Gray).
  - Drag a tab to reorder: the other tabs slide aside live (no insertion bar) with the strip animation, off under Reduce Motion. Tab › Move Tab Left / Move Tab Right (`⌥⇧⌘←` / `⌥⇧⌘→`) move the active tab one place within its pinned or unpinned group. A dragged file held over a tab spring-loads it and is never dropped on it.
  - Closed-tab stack (last 20 tabs) restored via `⇧⌘T`.
  - Tab groups: Save current tab layout by name, restore or append instantly.
- **Explorer Clipboard Operations**:
  - Cut (`⌘X`): Dims file row opacity to 45%.
  - Copy (`⌘C`): Places file URLs on macOS standard pasteboard.
  - Paste (`⌘V`): Copies files into the target directory, or moves them after a Cut. Nothing is overwritten silently: when a name is taken, the conflict sheet asks (see Name conflicts). Pasting a cut back into its own folder does nothing, and copying into the same folder makes a "name copy N" item (Duplicate).
  - Drop: moves within a volume, copies across volumes (Finder rule). `⌥` forces copy, `⌘` forces move. Never into the item itself or a descendant.
  - Drag payload: dragging a selected item carries the whole selection in visible order; dragging an unselected item selects and carries only that item. The payload is frozen at drag start, and a folder and its descendants are never carried as separate sources. Cancelling a drag changes nothing. A drag released where it would change nothing (back into its own folder, a folder onto itself, a sidebar favorite anywhere but a gap between rows) is declined, so the drag image slides back to where it started instead of vanishing. Reordered favorites glide into place (`0.25` s snappy; none with Reduce Motion). If a move cannot be rolled back completely, the alert names where the surviving items are.
  - **Name conflicts** (paste, drop, and later Extract and Put Back): one sheet, 520 pt wide, shows the existing and the new item side by side (64 pt preview, name, size or kind, modified date, "Newer"/"Older" on the date difference). Buttons: Stop (Esc), Skip, Replace, Merge (two real folders only) and Keep Both (the default, because it loses nothing). Apply to all appears when more conflicts can follow; Merge applies only to folder conflicts. Replace sends the old item to the Trash. Keep Both names the new item "name 2", "name 3" and keeps the extension. A link to a folder or a package is never merged into. Stop and failures keep the work already done, as one undo step.
  - Multi-item operations are all-or-nothing: a failure part-way rolls back the finished items. Failures show an alert; they are never silent.
  - Compress: one archive operation per pane; the status bar Stop button cancels it and removes its private partial output. Only a finished ZIP appears in the folder.
  - **Extension changes**: renaming a file (not a folder or dotfile) so its last extension changes or is removed opens a warning with Keep “.old” (default), Use “.new” / Use No Extension, and Cancel. Keep appends the old extension to the typed name. Adding an extension to an extensionless file and case-only changes do not ask. Every rename path goes through the same check.
  - Extract: runs in a private staging folder beside the archive. Entry names are listed and checked first (absolute or `..` paths are refused); only then is anything written. One top-level item lands directly, several go into a folder named after the archive, and the result goes through the shared name-conflict sheet. Stop in the status bar removes the staging folder. Unreadable or encrypted archives offer Archive Utility.
  - **Trash**: Put Back appears only for items with a Shark record of their original place (kept across launches); it never appears for unknown items, which offer Show in Finder instead. A missing original folder or a Stop leaves the item in the Trash and says why. Empty Trash is a destructive confirmation ("can’t be undone"), performed by Finder through Automation in the direct download (a denial offers Show Trash in Finder). The Mac App Store build may not send Apple Events, so it deletes the items in `~/.Trash` itself; until the user grants that folder it offers Grant Access… and Show Trash in Finder. Emptying clears the undo history. Opening a folder that takes longer than `200` ms shows a loading view ("Loading Trash…" for the Trash) instead of leaving the previous folder on screen; a large folder fills in `1000` items at a time with "Loading N of M…" in the status bar. In the direct download, without Full Disk Access Finder takes several seconds per call however few items are asked for, so the Trash is listed in one call while the listing from last time (kept in Caches, items no longer in the Trash dropped) shows with "Updating…".
  - Full Undo/Redo (`⌘Z` / `⇧⌘Z`) for every file operation: move, copy, duplicate, new item, rename, batch rename, compress, and trash. Undoing something Shark created moves it to the Trash, never deletes it.
  - Icon view rename uses a wrapping editor, cell width minus 4 pt wide (100 pt at the default size), centered, 12 pt, up to 5 lines then scrolls, floating over the cell without changing row height; the base name is selected first; Return commits, Escape cancels, losing focus commits; line breaks and tabs never enter the name; list view keeps the single-line field.
  - With a text field or the terminal focused, the Edit-menu shortcuts (`⌘X` `⌘C` `⌘V` `⌘A` `⌘Z` `⌘⌫`) edit text, not files.
  - Menu-command shortcuts are user-editable (Settings › Shortcuts, `ShortcutStore`); never hard-code a menu item's key or a palette label, use `.shortcut(.command)` and `ShortcutStore.label(for:)`. In-view keys (arrows, Return, Space, Home/End, type-to-select) stay fixed. A shortcut needs ⌘, ⌥ or ⌃ unless it is a function key; macOS-reserved keys and Shark's fixed keys cannot be assigned.
- **Subfolder Menus (QT-01 & QT-02)**:
  - Breadcrumb segment chevrons reveal cascading popover menus.
  - Subfolders open child menus on hover to arbitrary directory depths.
  - Mouse zones: empty folder space (double-click = up), item, tab (double-click = pin, middle-click = close), tab strip (wheel = switch tab), sidebar/path bar, anywhere (side buttons = back/forward). The Help window lists them all; keep it in sync.
  - Subfolder tip: a circular drop-down arrow on a material fill with a hairline border appears when a folder is hovered: `20` pt beside the name in the list, `26` pt in the top-right corner of the cell in the icon view and opens the cascading menu; ⌘-click opens in a new tab, ⌥-click copies. Toggle in Settings › Browsing.
  - Hover previews (QT-03): a non-activating floating panel beside the pointer (never steals focus) after a configurable delay, optionally only while holding Shift. Shows images (decoded off the main thread to at most `1024` px, with the whole aspect ratio kept; small animations stay animated), up to 40 lines of text (UTF-8/UTF-16/Latin-1, binary rejected), document thumbnails, and inline video/audio players with a seek bar. The pointer can move into the panel to use the controls. The panel sits `16` pt from the pointer on the side with room and is clamped inside the usable bounds of the display under the pointer (negative-origin displays included); content is capped to the same bounds so controls are never clipped.

---

## 6. Feedback & States (POL-03)

- **Feature discovery**: The welcome’s feature step uses `16` pt row spacing, explains that the complete catalog lives on the Shark website, and offers a direct View All Features link. Shark Help repeats the link above its mouse reference; the website remains the single public feature inventory.
- **Help menu**: What’s New and Shark Help; after a divider Share Shark with Friends, Rate Shark (Mac App Store only) and Request a Feature / Report a Bug; after another divider Shark Website, Source Code on GitHub and About Andrew Nasef, last. Developer tools live in a separate Debug menu, after Help at the far right, that exists only in debug builds.
- **First-run welcome**: A native `580 × 560` pt sheet appears once after the main window is ready: Welcome, essential features, then optional setup. Use a `72` pt app icon, `26` pt bold heading, `32` pt content insets, a scrollable body, and a fixed footer with Back, step count, Skip Setup, and Continue / Start Using Shark. Native controls, system colors, and no authored transition animation. Dismissing consumes the automatic offer; only the Debug menu of development builds reopens it. Already-default users still see the introduction, with the default-app action disabled.
- **What's New**: A native `580 × 560` pt sheet shown once per release after an update (never on first run, where the welcome appears), reopened from Help › What's New in Shark. `26` pt bold heading and version caption, then a `230` pt mock area (`14` pt corner radius, quaternary fill, `32` pt side insets) holding a simplified drawing of the feature, a title-2 title and a centered callout detail. Up to 5 highlight pages, then one Also in This Update page: a scrolling title-2 heading with New and Fixed lists (headline titles, callout rows with an accent plus or green check glyph, `40` pt side insets). Footer: Back, page dots (`7` pt, accent for the current page), Skip, and Next / Got It. Mocks are drawn from shared pieces (a `10` pt-radius mock window with traffic lights, file rows, buttons, pills, placeholder bars) and hidden from accessibility.
- **Folder integration**: Default-folder-app status comes from macOS and refreshes on activation. Changes require an explicit button press and system consent where requested; controls disable during the request. Verify the actual association before showing success. If the modern API rejects the folder type with `paramErr (-50)`, use the public Launch Services folder handler API; never fall back after denied consent. General settings offer Make Shark Default and Restore Finder. When both APIs reject folder changes, Shark writes the per-user folder-handler and `NSFileViewer` preferences itself (never erasing other default-app entries, never replacing another app's file viewer) and shows a caption in primary text that the change applies after a restart; the status line keeps showing the real current default. A second request while that preference is still unapplied says so in red instead of promising another restart. Restore Finder removes what Shark wrote. Where the preference can't be written (sandboxed builds), show a truthful unchanged status and Manual Setup: a native `560` pt wide sheet with `28` pt padding, separate copyable Shark/Finder commands, a second copyable pair for the `NSFileViewer` file-viewer preference (set and delete), and explicit restart/compatibility guidance. Never claim pending preferences are active. The welcome’s setup page and Privacy settings offer a Full Disk Access settings link with manual instructions; access is optional, never auto-granted, and never marked granted just because Settings opened. Show the running bundle’s selectable path and a Show Shark in Finder action so users can add the correct copy with + and ⇧⌘G, including development builds outside Applications.
- **External folder opening**: Reuse a matching visible pane, otherwise append/select a new tab. Resolve symbolic links for matching; preserve locked tabs and existing sessions. Reopen the main window if closed. Unsupported URLs, files, missing folders, and packages report an error. Folder defaults do not replace Finder-specific reveal commands or system file dialogs.
- **Folder size window**: Opened by Calculate Size (folder context menu) and Calculate All Folder Sizes (command palette). `320` pt wide, not resizable, close button only, titled with the folder name or “Folders in <folder>”. `20` pt padding, `12` pt spacing. A `48` pt folder icon sits beside the size (title-2 semibold, monospaced digits) and the item count (callout, secondary), with a mini spinner and “Calculating…” while it runs. Footer: Cancel (Esc) while running, then Done (Return). Closing the window stops its calculation; the contents of apps and other packages count. The status bar reads “N selected (Calculating…)” while a selected folder is measured and omits the size for a folder not yet calculated.
- **Customize Folder Icon sheet**: `20` pt padding around two columns, `190` and `420` pt wide with `20` pt between, `372` pt tall for every kind of badge so the sheet never jumps. Left: a live `160` pt preview, the folder name, then the badge's Color (symbols and text), Size (`0.4`–`1.8 ×`), Opacity (`10`–`100 %`), Horizontal and Vertical (`±0.3` of the icon) and Reset Badge. Right: nine `28` pt folder swatches and a color well for any other color, a segmented Symbol / Emoji / Text / Image / None, and its editor. Symbols sit in an 11-column grid of `30` pt cells with search and a category menu; Suggested is the short set, and a search there covers every symbol. A custom folder color shifts the gray folder so its front is exactly that color. The automatic badge color is `30 %` black, or `75 %` white on dark folders.
- **Empty State**: Centered folder icon, title "This Folder is Empty", and action button "New Folder".
- **Permission Denied State**: Shield icon, title "Access Restricted", description explaining Full Disk Access requirement, and button opening System Settings directly.
- **Loading State**: Smooth indeterminate circular indicator with ease-in fade.
- **AirDrop page**: Replaces the listing while AirDrop is the sidebar place. A `72` pt stroked AirDrop glyph, title-2 heading and a callout caption sit inside a dashed drop zone (`14` pt corner radius, `1.5` pt stroke, `6`/`5` dash, `28` pt padding, at most `460` pt wide, at least `220` pt tall) that turns accent-tinted while files hover over it. Below it: a prominent Send button for the files that were selected (only when AirDrop accepts them), Choose Files…, then a caption line with who may discover this Mac and an Open AirDrop Window link. The selection is cleared when the page opens so menu commands never act on hidden files; Back returns to the folder.

---

## 7. Accessibility & Motion (POL-04)

- **VoiceOver**: All buttons, tabs, split containers, breadcrumb buttons, and view pickers provide explicit `.accessibilityLabel` and `.accessibilityHint`.
- **Reduced Motion**: Respects `@Environment(\.accessibilityReduceMotion)`, replacing spring zoom animations with direct opacity crossfades.

---

## 8. Terminal, Toolbar, Photo Viewer & Languages

- **Terminal**: one shell per window, owned by the window rather than the drawer, so hiding the drawer or changing tabs and panes keeps the process and scrollback. Keyboard ownership follows the AppKit first responder: opening the drawer focuses the shell, clicking the file list returns the arrow keys to it, and with the terminal focused `⌘+` `⌘-` `⌘0` change only the terminal text (default `12` pt, `8–36` pt, remembered). The drawer starts at `220` pt and is resized by dragging its top edge. Browsing never sends input; Use Current Folder copies a quoted `cd --` command (button briefly reads "Directory command copied") rather than typing into a prompt that may hold unfinished input. A shell that exits shows Restart over the dead terminal; restart and terminate are explicit, with confirmation while a command may be running. Terminal text always lays out left-to-right, even in Arabic. The drawer follows light and dark mode: the header uses the window background, the shell the system text and text-background colours.
- **Toolbar search field**: a `28` pt glass capsule whose width follows the detail column (18 %, between `130` and `220` pt, `ToolbarConfiguration.searchWidth`) with a 14 pt magnifier (the scope menu) and 13 pt text, so the placeholder and a typical query stay readable.
- **Toolbar**: Display mode is AppKit's (Icon Only, the default, or Icon and Text, chosen by right-clicking the toolbar); Shark sets each item's native label and palette label and never restyles AppKit's private toolbar or sheet views. Navigation and Location stay one inseparable group, followed by Path, View, Group, Share, Split, Terminal, Action, and Search. Items have stable IDs and AppKit owns the saved layout (shared by all windows), Customize Toolbar…, and overflow; narrow windows overflow natively. The Location capsule width is measured from the installed items (`100` pt minimum) rather than assumed. Every toolbar command remains reachable from menus and shortcuts when its button is removed. Tags are real Finder tags: the Tags column is hidden by default and shown from the Details header menu.
- **Menu icons**: every right-click menu action has an SF Symbol (`Button(_:systemImage:)`), one symbol per meaning across menus (Duplicate `plus.square.on.square`, Open in New Tab `plus.rectangle.on.rectangle`, Copy Path `link`, Trash `trash`, Show in Finder `folder`). Submenu leaves such as Full Path and per-app Open With entries stay text-only; the menu bar keeps standard text items.
- **Context menus**: one target is captured when the menu opens: the clicked item, or the whole selection when the clicked item is part of it. Order: Open (Open With, Shark Photo Viewer, Shark Preview, Open in New Tab), Quick Look, Share, Show in Finder; clipboard; rename, duplicate, compress; Copy Path; Calculate Size; Move to Trash. Open With lists only applications that can open every selected file. Opening more than `20` items asks first; several folders open in separate tabs.
- **Photo viewer**: a separate `1000 × 760` pt window (minimum `600 × 440`) over an immutable snapshot of the folder's filtered and sorted images, or of the selected images only. Controls: previous/next (arrow keys, disabled at the ends), Fit, Actual Size (one image pixel per display pixel), zoom `0.1×–8×` (`⌘+`, `⌘-`, pinch), drag to pan, double-click to toggle Actual Size, view-only rotation, slideshow (`4` s per photo; stops at the last photo, on any interaction, error, or when the window is inactive), information line, full screen, and a `78` pt thumbnail strip. Zoom, pan, and rotation reset when the photo changes. Images decode off the main thread up to `4096` px (full resolution only for Actual Size, with a notice when memory limits reduce detail); animation stops when the window is inactive or Reduce Motion is on. Escape leaves full screen first, then closes. A missing or damaged file shows an explanation in place and Next still works.
- **Languages**: English, Arabic, Spanish, French, German, Brazilian Portuguese, Simplified Chinese, and Japanese. Settings › General › Language stores a stable ID (`system`, `en`, `ar`, `es`, `fr`, `de`, `pt-BR`, `zh-Hans`, `ja`) and applies after a relaunch that Shark offers immediately (Restart Now / Later; never automatic, since a running terminal command would end). The relaunch waits for the old process to exit so two copies never run. Arabic text follows its own direction; window layout mirrors when macOS uses a right-to-left interface. File names and paths are wrapped in first-strong isolation so mixed-direction names stay readable. Storage keys, paths, shell commands, extensions, and tab names are never translated. Counts use format keys so each language controls its plural wording.

## Large collections and work lifetime

- Folder Tree uses a retained flattened row projection and lazy rows. Hover feedback stays within a row. Reopening a branch restores remembered expanded descendants; hidden-file changes invalidate their listings, and collapsed branches are not read until reachable again. Keyboard focus and active-folder reveal scroll to offscreen rows.
- Directory ordering is retained until items or sorting changes. Search filters that order in This Folder; Subfolders and This Mac replace the listing with Spotlight results (delivered ranked, resorted only after the user picks a sort; `250` ms typing debounce; only the latest query may publish) and a non-indexed volume uses a name-only walk reporting items checked. selection lookup and totals use the visible-item index. A sort-field/direction change is atomic. Filesystem notifications coalesce for `150` ms; explicit refresh is immediate, and only the latest request may publish results.
- Icon zoom keeps the previous valid raster while loading a replacement. Thumbnail demand rounds up to `32` pt steps; display geometry remains continuous and follows the existing `48–192` pt zoom limits. File revision, requested size, and display scale still distinguish cached rasters.
- Folder-size scans run at most two at once. Clearing the cache cancels pending and active work and prevents late results from repopulating it.
- Cascading menus show the existing Loading… placeholder while directory discovery and sorting run off the main actor. Each menu loads once per popup; opening a new popup reads fresh contents. Menu artwork is prepared in batches of 16, with the existing 500-entry cap and Open to See All action.
- Photo windows retain one ImageIO source each for the current photo. A shared permit keeps full-image raster decoding serial across windows; strip thumbnails use the separate bounded thumbnail scheduler. Existing raster size limits remain in force.
- Middle-click routing uses one shared monitor for mounted targets; clipping, owning window, hidden state, and teardown decide which target can act. Mouse bindings do not change.

- **Tag dots**: up to three 7 pt circles overlapping slightly, in Finder's label colors, then a `+N` count for the rest; trailing the name in list/column rows, centered below the name in icon/gallery. The group is one accessibility element labelled “Tags: …”. Sidebar tag rows use a 10 pt color circle and the selected highlight while their search is active.

## 9. Servers (SFTP)

DMG and Homebrew builds only (`#if Sparkle`); the App Store build shows none of these surfaces. Every surface reuses an existing Shark view and system colors; measurements below are points.

- **Connect to Server**: `480` wide (was `420`), `16` padding, `12` stack spacing. The suggestions list is one `176` tall `List` with `24` rows in two sections, Recent Servers (saved servers, newest first, with a Remove button) and SSH Config Hosts (alphabetical, only when `~/.ssh/config` has a non-wildcard `Host`, never repeating a saved one). Typing filters both live and never edits the address field. Connect opens a new tab, or the active pane of a split tab (a locked tab still gets a new tab). One click fills the field, double-click or Return on a row connects, Arrow Down moves from the field into the list. A password typed into the address is dropped, with the note "Passwords in the address are ignored. Shark asks for it when you connect."
- **Credential and host-key sheets**: credential sheet `420` wide, host-key sheet `440` wide, both `16` padding with a `32` pt symbol in secondary and a `24` gap to the text. The field is a `SecureField`; Remember in Keychain is unticked by default and hidden for one-time codes; a server's own prompt is shown verbatim, capped at `120` characters. Cancel is Esc and Connect is the default. The host-key sheet shows the server and a monospaced `11` pt SHA256 fingerprint in a `quaternary` box (`8` radius, `12` padding); Return and Esc both cancel, and Trust and Connect has no key equivalent. A changed host key is an error state in the pane with an `ssh-keygen -R` command box and Copy Command, never a sheet and never an accept path.
- **Servers sidebar section**: sits directly below Locations and above Tags in both sidebar styles, only while a server is saved, one row per saved server folder (newest first; when a server has more than one, each label reads `folder — host` and its home row reads just the host; the dot marks the row whose folder holds the pane's folder), with the usual `12` semibold header and `26` hit area. Rows are `32` tall with a `22` icon slot (`server.rack`), the `14` pt sidebar label and a fixed `20` trailing slot: empty when disconnected, a mini spinner when connecting, `eject` when connected, an orange `exclamationmark.triangle.fill` when failed. Click opens in the pane, ⌘-click or middle-click in a new tab. Rows accept no file drops. The context menu order is Open in New Tab, Connect, Disconnect, Remove from Servers (which deletes the saved password only with the server's last row). Disconnecting during a transfer asks first with Cancel as the default. Keyboard focus follows the other sections: Left/Right and Space/Return on the header, Return/Space on a row. Go › Disconnect from Server has no default shortcut.
- **Remote pane states**: the Connecting view appears only after `200` ms and fades in over `150` ms ease-out, with no fade under Reduce Motion. A pane that already shows a listing keeps it and shows "Reconnecting…" in the status bar. The failure and disconnected views share one anatomy (`44` pt light symbol at `0.6` opacity, `15` semibold title, `12` body up to `320` wide, small buttons) and each offers one next step: Reconnect, or Go Back, Go Up and Try Again for folder errors. Show Details lists the last 5 lines of ssh output, monospaced and never auto-expanded.
- **Path bar, tab and window title**: the first breadcrumb segment is the server (`server.rack` then alias or host) and stands for `/`; its tooltip and ⌘L text read `user@host:/path`, with `:port` only when not `22`. Tabs and the window read `folder — host` (just the host at the root, `host…` while connecting). No tab icon. Remote locations are never added to Recents.
- **Remote item actions**: what cannot work on a server is hidden, not disabled: Open With, tags, Compress and Extract, Duplicate, aliases, Share, Show in Finder, Calculate Size and the wider search scopes. Icons are generic type icons with no thumbnail, hover preview or tag dots, and gallery and Miller show "Press Space to preview". Servers have no FSEvents refresh, so ⌘R and Reload read the folder again. Add to Sidebar (`sidebar.left`) on a single server folder and on a server pane's background saves that folder to Servers. Rename, New Folder and Delete are not added to Undo.
- **Transfers**: the existing `340` pt popover. At most two jobs run per server and the rest show "Waiting for other transfers". Downloads show polled progress, uploads are indeterminate ("Uploading…"), and there is no Pause. Failed and Not uploaded rows carry an orange glyph, a plain reason and Retry (plus Show Copy and Discard for edits). The status bar shows "%d not uploaded" with an orange glyph even when nothing else is running.
- **Alerts**: the edit conflict defaults to Keep Server Copy and Overwrite is destructive; the quit warning appears only while an upload is pending, with Cancel as the default and Quit Anyway destructive; Delete Permanently… says the server has no Trash and defaults to Cancel; Discard defaults to Cancel. Destructive buttons are never the default.
- **Quick Look**: Space downloads the file behind a cancellable "Preparing preview of …" row, up to `50` MB. A larger file shows "Too large to preview (over 50 MB). Open it to view." in the status bar for `5` s instead of an alert, because Space is pressed while scanning a list.
