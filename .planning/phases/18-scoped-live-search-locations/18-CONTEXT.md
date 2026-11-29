# Phase 18: Scoped Live Search Locations — Context
Goal: search beyond the current folder with live Spotlight results, a name-only walk for unindexed volumes, and results that behave as a location.
Decisions: scope menu inside the toolbar search field (This Folder / Subfolders / This Mac + Name Only); ⌥⌘F = This Mac; results replace the listing while the origin folder stays `currentURL`, so Escape/Back/opening a folder return to it; paste and New Folder/File are refused while results show.
