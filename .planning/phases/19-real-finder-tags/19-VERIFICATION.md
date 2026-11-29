# Phase 19 verification (partial, honest)

Automated: `swift test` 287 pass incl. xattr round trip, toggle, set, decode, sort key, undo/redo.

Live in the running app (driven through argent):
- Tag dots under a tagged file in icon view.
- Sidebar Tags section with seven rows and accessibility labels.
- Item right-click menu: a live retest found it had NO Tags entry (only the background menu had it). Fixed in `DirectoryView.swift`; the Tags submenu now appears on the item menu.
- Sidebar tag click: with Spotlight off it returned an empty folder (bug). Added a fallback that walks the home folder reading tags when Spotlight finds nothing. Retested live: "Red" now lists the tagged file with its dot.
- List view: dot shown beside the name; Tags column enabled from the header right-click menu and shows the dot.

NOT verified live:
- Tags submenu toggles and the Tags… alert: argent cannot open a SwiftUI submenu (a tap on the parent item closes the menu).
- Inspector Tags row, dots in column and gallery views, Tags column sort.
- Spotlight-backed tag search (indexing is disabled on this Mac); only the walk fallback ran.

Known gaps:
- The tag walk fallback covers the home folder only and reads each file's xattr, so it is slow on large homes.
- The sidebar lists only the 7 standard tags, not other tags in use. Custom tags have no color picker.
