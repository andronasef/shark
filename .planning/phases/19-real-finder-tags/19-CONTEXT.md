# Phase 19: Real Finder Tags

Goal: edit, display, sort and search actual Finder tags (TAG-01..03).

Decisions: tags live in the xattr `com.apple.metadata:_kMDItemUserTags` (binary plist of "Name\nColorIndex"), read in `FileSystemService.makeItem`. Tag search reuses Phase 18's Spotlight (`kMDItemUserTags == name`). Tags column uses SwiftUI `TableColumnCustomization` with `.defaultVisibility(.hidden)`. Custom tag names are typed in an alert (comma separated); no tag-color picker.
