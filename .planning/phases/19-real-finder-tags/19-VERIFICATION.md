# Phase 19 verification (partial, honest)

Automated: `swift test` 287 pass incl. xattr round trip, toggle, set, decode, sort key, undo/redo.

Live in the running app (driven through argent):
- Tag dots under a tagged file in icon view.
- Sidebar Tags section with seven rows and accessibility labels.
- Item right-click menu: a live retest found it had NO Tags entry (only the background menu had it). Fixed in `DirectoryView.swift`; the Tags submenu now appears on the item menu.
- Sidebar tag click switches to a tag search and shows the empty state.

NOT verified live:
- Tags submenu toggles and the Tags… alert: argent cannot open a SwiftUI submenu (a tap on the parent item closes the menu).
- Sidebar tag results: Spotlight indexing is disabled on this machine (`mdutil -s /` reports disabled), so a tag search returns nothing here and can't be checked.
- Inspector Tags row, Tags column show/sort, dots in list/column/gallery views.

Known gaps:
- While Spotlight is unavailable, a tag search shows "This Folder is Empty", which is misleading. A walk-based fallback (as in Subfolders search) would fix it; deferred to Phase 22 (SMART).
- The sidebar lists only the 7 standard tags, not other tags in use. Custom tags have no color picker.
