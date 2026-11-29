# Phase 20 verification (honest)

Automated: `swift test` green (ServerAddress, RecentServers, PlaceSetting, SpringLoader, CloudState, Recents).

Verified live in the running app (argent):
- Recents row opens the virtual 30-day list; Network row opens Connect to Server; Go › Connect to Server… (⇧⌘K).
- Settings › General › Sidebar Places toggles hide/show rows (settings reset afterwards).
- Spring loading: a held drag opens a folder, a path segment and a tab.
- Phase 19 recheck done (item Tags menu fixed, walk fallback for tag search).

NOT verified live:
- A real server connection (would trigger the macOS dialog).
- Spotlight-backed Recents and tag search (indexing is off on this Mac); only the home-folder walk fallback ran.
- iCloud (CLOUD-01/02): no iCloud Drive on this Mac. Code and CloudState unit tests exist; badges, Download Now, Remove Download and download-before-open were never seen working.
- Space-key immediate open and cancel-on-leave: unit-tested only.

Scope notes: Network is an action (Connect to Server), not a Bonjour browser. AirDrop is an action; a real share action is Phase 22 (AIR-01).
