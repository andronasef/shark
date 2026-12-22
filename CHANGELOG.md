# Changelog

All notable changes to the Shark file manager project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.2.1] - 2026-12-22

### User Changelog
- **Folder Icons, Your Way**: any folder color, thousands of symbols to search, your own text or picture, sized and placed as you like.
- **Eject in One Click**: disks and disk images get an eject button, and their files leave the window with them.
- **Look Inside Apps**: right-click any app or bundle and choose Show Package Contents.
- **Copy Anything Finder Can**: locked or read-only folders and virtual machines now copy to other disks instead of failing.
- **Sidebar on macOS 27**: Recents no longer hides behind the window buttons.

### Added
- Right-click an app or other bundle › Show Package Contents opens it like a folder; hold ⌘ for a new tab (GitHub #7).
- An eject button beside every ejectable, external or network volume in the sidebar, in Places and Folder Tree (GitHub #7).
- List view: right-click a column heading to hide or show Size, Date Modified and Kind, as Tags already could (GitHub #7).
- Themes color every second row in List: a faint tint by default, or the theme's own color with Alternate rows in the designer (`alternatingRow` in a theme file) (GitHub #9).
- Settings › Themes › Folder color: blue (default), any of the other bundled colors, or Match Accent Color, which follows the theme's or the Mac's accent (GitHub #9).
- Customize Icon…: any folder color besides the nine (with the color picker's eyedropper); every SF Symbol of your macOS, with search and categories, beside the short set; text in any installed font; an image placed on the folder as well as replacing it, chosen from a file or pasted; a color for symbols and text; size, opacity and position for every badge; and Export…, which saves the icon as an `.icns` file.

### Fixed
- When a disk is unmounted, in Shark, Finder or by unplugging it, panes and tabs showing it go to the home folder instead of keeping its files on screen, and Back and Forward forget it (GitHub #7).
- List view: double-clicking opens the item anywhere on its row. Before, only the name itself reacted, not the empty space beside it or the other columns. In every view, a double click is no longer missed when Shark is busy after the first click (GitHub #7).
- Copying a folder or bundle that is locked, read-only or has a deny ACL (or holds such a folder), and copying a locked file, no longer fails with "Operation not permitted" and no longer leaves a hidden `.shark-copy-…` folder at the destination. The copy keeps the original's lock, permissions and dates (GitHub #7).
- Copying a folder or app that holds a socket or named pipe, as a virtual machine can, no longer fails with "Operation not supported". They hold no data and are left out of the copy.
- Disconnect from a server stays disconnected. When it cancelled a running transfer, the pane could reload and quietly open the connection again.
- Website: secondary text and the theme button are readable in dark mode when the system reduces transparency or increases contrast.
- The top of the sidebar no longer slides under the window buttons on macOS 27: a layout pass that reports no toolbar inset is ignored (GitHub #8).

## [1.2.0] - 2026-12-20

### User Changelog
- **Themes**: pick Midnight, Ocean, See-through, Dracula, Nord and more, or design and share your own.
- **Archives Your Way**: browse a ZIP, 7z or RAR and drag out what you need; compress to any format, with passwords.
- **New Ways to View**: Mosaic shows photos whole, Disk Usage shows what fills a folder, and List opens folders in place.
- **Split as You Like**: split any pane right or down again and again; the pane you're in glows.
- **Custom Folder Icons**: give any folder a color and symbol, an emoji or your own image; Finder shows it too.

### Added
- Settings › Themes: a gallery of live previews to restyle Shark: Midnight, Ocean, See-through (the desktop shows through; a slider sets how much), Dracula, Nord, Catppuccin, Tokyo Night, Gruvbox, Solarized Light, One Dark and GitHub Light. Shark (System) keeps the native look and stays the default. A theme colors the sidebar, folder views, selection, toolbar capsules, status and path bars, and sets light or dark mode.
- Theme designer: New Theme… or Duplicate and Edit… opens an editor with a color for each surface, light or dark, an optional see-through window and a live preview. Custom themes are kept in `themes.json` in Shark’s Application Support folder; Export… saves a `.sharktheme` file and Import… loads one.
- Right-click › Compress… opens a small options window: archive name, format (ZIP, 7z, tar.gz, tar.xz), compression (No Compression, Fast, Normal, Smallest), an optional ZIP password (AES-256; Mac's Archive Utility can't open those, Shark, Keka, 7-Zip and WinRAR can), One archive per item, and Leave out Mac-only files (`.DS_Store`, `._` files, `__MACOSX`). Format, compression and the leave-out choice are remembered; the password never is. Archives get a free name (`Archive 2.zip`) instead of overwriting, are built in a temporary folder so a failure leaves nothing half-written, and can be undone.
- Right-click on an archive offers Extract Here (one item beside the archive, several in a folder) and Extract to “name/” (always into a folder named after the archive); with several archives selected, Extract Each to Its Own Folder.
- Extracting a password-protected archive asks for the password, and asks again when it is wrong, instead of sending it to Archive Utility.
- Archive window: double-click a ZIP, 7z, RAR, tar or similar archive (or right-click › Show Contents) to list what is inside, with sizes and dates. Double-click a folder to open it, a file to open a copy in its app. Drag an item out, to Finder, another app or a Shark pane, to extract only that file or folder (when that takes more than two seconds, a window shows its progress with Cancel); Extract puts the selection (or, with nothing selected, everything, like Extract Here) beside the archive. ZIP, 7z, tar.gz and tar.xz archives can be edited: drop files in to add them to the folder shown (a same-named item is replaced after asking), and Delete from Archive… removes items after asking. Password-protected archives ask once per window and keep their password when edited. RAR and other formats are read only.
- Settings › Browsing › Archives › "Double-clicking an archive": Show its contents (default), Extract Here, or Open with the default app.
- Settings › Browsing › Archives › "Show options when compressing" (on by default). Off, Compress makes a ZIP right away, like Finder.
- Right-click › Customize Icon… on one or more folders picks one of Shark's nine folder colors with a symbol (42 to choose from) or an emoji, or any image file, previewed live. Save As › Folder Icon writes it the way Finder's Get Info does, so Finder and other apps show it too; Save As › `.folder-icon.png` writes a hidden image inside the folder instead, which goes wherever the folder goes (Git, sync, other Macs) but only Shark shows. Saving one kind removes the other, and Reset to Default removes both (the hidden image goes to the Trash). Not offered for server folders or packages.
- A folder holding a `.folder-icon.png` shows that image as its icon in Shark, with nothing to set, like Windows' desktop.ini; it takes precedence over the Finder icon.
- Each folder remembers its own view mode, sort field and direction, icon size and Group By, for Mac and server folders. They are kept in `~/Library/Application Support/Shark/folder-views.json` (the 1,000 most recently used folders; a server folder is stored as `user@host[:port]:/path`, never with a password). A folder you never changed opens with the defaults, and only a change you make is saved: Search, tags, Recents and AirDrop never write to the folder underneath. Renames, moves and Undo/Redo done in Shark carry a folder's entry, and its subfolders', to the new path. View › Use as Defaults sets the defaults from the current pane (rebindable in Settings › Shortcuts), and Settings › Browsing › Apply to All Folders… asks first, then resets every folder to the defaults.
- Add to Sidebar on a server folder's context menu and on a server pane's background menu saves that folder to Servers (DMG and Homebrew versions).
- View › as Mosaic (`⌘6`, also in the toolbar's View control, the command palette and Settings › Browsing › Default view) lays pictures out whole in justified rows that run edge to edge: each keeps its shape (read from the file's header, EXIF rotation included) and nothing is cropped. Other items are square tiles with their icon and name. The zoom slider in the status bar sets the row height. Click, double-click, drag, drop onto folders, middle-click, hover previews and the context menu work as in Icons.
- View › as Disk Usage (`⌘5`, also in the toolbar's View control, the command palette and Settings › Browsing › Default view) shows the folder as a treemap: every item is a tile as big as the space it takes, colored by kind (folders, apps, images, movies, audio, archives, code, documents). Folders are measured in the background, two at a time, and join the map as their sizes arrive; the header shows the total and how many folders are still being measured. Tiles big enough show the name and size, every tile shows both on hover. Click, double-click, drag, middle-click and the context menu work as in the other views. Server folders are not measured.
- List view opens folders in place, like Finder: click the arrow beside a folder, or press → (← closes it, or moves from an item to its folder), to show its items indented below it. Each open folder is read once and refreshed with the pane; open folders follow the pane's sort and Group By and close when you leave the folder or switch view. Works for server folders too.
- Split any pane again: View › Split Right (`⌘D`) and Split Down (`⌥⇧⌘D`), also on each pane's header with a Close button, build rows and columns of panes. View › Close Pane (`⌥⌘W`) and Next Pane (F6) close or move between them, and the command palette has all three. A new pane shares its row or column equally with its neighbours, and the line between two panes drags to resize them. The active pane has an accent border and glow. F3 still opens or closes a second pane. All are rebindable in Settings › Shortcuts, and the layout comes back with the session (older sessions still open their two panes).
- Tab › Move Tab Left and Move Tab Right (`⌥⇧⌘←` / `⌥⇧⌘→`), rebindable in Settings › Shortcuts, disabled at the ends of the pinned or unpinned group.

### Changed
- Splitting and closing panes is quicker: panes are laid out once in a flat layout instead of nested split views, so the other panes keep their state and thumbnails instead of being rebuilt. Recent folders are saved in the background, so opening a folder no longer waits on that file.
- An idle server connection now stays open for an hour instead of 10 minutes (ssh `ControlPersist`), so going to local folders and back no longer asks to sign in again. Quitting still closes every connection Shark opened, including ones a transfer started on its own.
- Mac App Store build: Shark no longer sends Apple Events to Finder, because App Review refused the `com.apple.security.temporary-exception.apple-events` entitlement for `com.apple.finder` (guideline 2.4.5(i)). The exception and `NSAppleEventsUsageDescription` are gone from that build, and Finder's Empty Trash and Trash listing compile only into the DMG and Homebrew versions. In the App Store build, Empty Trash deletes the items in the user's Trash folder itself after the confirmation; if Shark can't read the folder yet, it offers Grant Access… (then empties) or Show Trash in Finder. The Trash's access view offers Grant Access… instead of Full Disk Access, which a sandboxed app can't use. `package.sh` now refuses App Store entitlements that hold a temporary exception.

### Fixed
- Folders with a custom icon (set in Finder, by another app, or with Customize Icon…) now show that icon in every view instead of Shark's plain blue folder.
- Sidebar clicks and hover act on the row under the pointer on macOS 27 (GitHub #6). The sidebar took the toolbar's top inset when drawing but not when hit-testing, so both landed one row low. It now adds the inset as plain padding and uses ordinary per-row hover, so the sidebar looks and behaves the same on macOS 26.
- Connecting to a second folder on a saved server no longer replaces the first: Servers keeps one row per folder, labelled `folder — host` when a server has several, and existing saved servers carry over. Remove from Servers deletes the saved password only with that server's last row (GitHub #1).
- Connect to Server opens the server in the active pane when the tab is split, instead of a new tab (GitHub #1).
- Disconnecting from a server during an upload keeps it disconnected: a folder reload already under way could mark it connected again.
- Calculate Size now opens a small window with the running total and item count, Cancel while it counts, then the final size and Done; Calculate All Folder Sizes in the command palette opens the same window for every folder in the current location. Apps and other packages now count toward a folder's size. The status bar reads Calculating… instead of Zero KB while a selected folder is measured, and leaves the size out for folders not yet calculated (Get Info's multi-item summary too).
- Dragging tabs to reorder them works again: the spring-loading drop target no longer swallows tab drags, the other tabs slide aside live, a move to the right no longer lands one slot too far, drag state is cleared when a drag ends outside the strip, and text dragged in from other apps is refused.
- Settings › Browsing › Default View Mode and "Show hidden files and dotfiles by default" now apply to every new tab and split pane, including tabs opened by Connect to Server, which before always opened in Icons with hidden files off. Restored and duplicated tabs keep their saved view, a saved view that can't be read falls back to the setting, and applying a saved hidden-files value no longer reads a folder (or connects to a server) for a tab that isn't shown.
- Mac App Store build: the Trash location now comes from the real home folder, not the app's sandbox container, so the Trash row and Empty Trash point at `~/.Trash`.

## [1.1.0] - 2026-12-04

### User Changelog
- **Connect to SFTP Servers**: open a server with your existing SSH keys and settings (DMG and Homebrew only).
- **Servers Work Like Folders**: browse, copy, drag, rename and delete on a server in tabs and split panes.
- **Edit Server Files Directly**: open a server file in its app, and every save goes back to the server.
- **Servers in the Sidebar**: saved servers sit in the sidebar with their status and one-click disconnect.

### Added
- SFTP servers (DMG and Homebrew versions only; the Mac App Store build compiles none of it). Shark drives the OpenSSH that ships with macOS (`ssh -M` with one ControlMaster per server, and `sftp` batches over it), so keys, ssh-agent and `~/.ssh/config` work and no protocol library is bundled.
- Connect to Server: accepts `sftp://user@host:port/path`, `user@host` and Host names from `~/.ssh/config`. The window is 480 pt wide with a filtered list of Recent Servers and SSH Config Hosts (wildcard hosts are skipped). A server opens in a new tab on its real home folder; a password typed into the address is dropped with a note. Saved servers keep only user, host, port and path, and remote tabs restore on the same folder without connecting until they are shown.
- Sign-in: passwords, key passphrases and verification codes are asked in native sheets through Shark's own SSH_ASKPASS helper (an owner-only, token-checked socket). Remember in Keychain saves a password or passphrase only after the connection worked, and is not offered for one-time codes. An unknown host shows its SHA256 fingerprint (Return and Esc both cancel); a changed host key is refused with an `ssh-keygen -R` command to copy, never a prompt to accept.
- Browsing: a server pane works in tabs, split panes and all four views, with sorting, the filter, the path bar (rooted at the server, with a subfolder menu), Back, Forward, Up, ⌘L with remote paths and addresses, and `folder — host` tab titles. Every open and reload reads the folder fresh from the server; there is no live refresh and no thumbnails, hover previews, tags or free-space figure. Eleven connection states (connecting, disconnected, connection lost, sign-in failed, timeout, not found, refused, host key changed, permission denied, folder missing, unknown) each name one next step, and an idle connection reconnects silently.
- Transfers: copy, cut and paste, and drag, between this Mac and servers and inside a server, folders included, keeping dates and permissions. Command-drag or cut moves, Option-drag copies, and dragging server items onto Finder downloads a copy. The Transfers list shows progress with Cancel and Retry, runs two jobs at a time per server, and the collision sheet reads a fresh listing and says that replacing on a server can't be undone.
- Open and edit: opening a server file downloads a copy into its default app and each save uploads it back. A server copy changed meanwhile raises a conflict alert (Keep Server Copy by default, or Overwrite). Failed saves stay as Not uploaded rows with Retry, Show Copy and Discard, retry on reconnect, appear as a count in the status bar, and quitting warns first.
- Quick Look: Space on a server file previews a downloaded copy up to 50 MB, behind a cancellable Preparing preview row; Space again or Esc cancels. A larger file shows a 5 second status-bar note instead.
- Servers sidebar section between Locations and Tags with a spinner, failed triangle and eject button per row; click, ⌘-click or middle-click opens, and the context menu offers Open in New Tab, Connect, Disconnect and Remove from Servers (which also deletes the saved password). Disconnecting during a transfer asks first. Go › Disconnect from Server has no default shortcut.
- Open in Terminal on a server folder starts an ssh session there over the open connection, and Copy ssh Command is offered. The Inspector shows name, kind, size, date and permissions, and search filters the folder on screen.
- Rename and New Folder on servers. Servers have no Trash, so Delete Permanently… (⌘⌫) always asks first with Cancel as the default, and links are removed without touching their targets. Actions that cannot work on a server are hidden, not disabled. None of these are added to Undo.
- Help › Shark Help lists the server drag and sidebar mouse bindings, and the Features page has a Servers (SFTP) group.
- Transfer counts, the quit warning and permanent-delete texts are plural-aware in all 8 languages.

### Changed
- Connect to Server accepts sftp:// and ssh-config hosts in the DMG and Homebrew versions; smb://, afp:// and nfs:// are still handed to macOS. The website, `llms.txt` and the product docs now describe server support instead of saying Shark has no remote client.
- Remote locations are never recorded in Recents or recent folders.

### Fixed
- A stopped or failed upload, Replace or saved edit no longer leaves a half-written file on the server: it arrives under a hidden name and takes the real one only when complete.
- Quitting while server transfers run now asks first, stops them cleanly and closes every server connection instead of leaving it open for up to 10 minutes.
- Settings › Folder integration: two labels were missing from every translation and now follow the app language.
- Check for Updates… in DMG and Homebrew copies said alpha.6 was up to date when alpha.7 was out: releases now carry an increasing build number, which Sparkle compares.

## [1.0.0-alpha.7] - 2026-12-03

### User Changelog
- **Safer Copying**: a copy that can't read a file now stops with an error instead of quietly leaving it out.
- **Smoother Renaming**: arrow keys and mouse selection now work inside the rename box, and clicking away saves the new name.
- **Much Faster Shark**: huge folders open in seconds, and selecting, drag-selecting, Recents and hiding the sidebar stay smooth.
- **Terminal Matches Your Theme**: the terminal drawer is light in light mode and dark in dark mode, so its header is readable.
- **Your Own Shortcuts**: change the key for any menu command in Settings › Shortcuts; Settings is also simpler, with fewer tabs.

### Added
- Settings › Shortcuts: change or clear the keyboard shortcut of every menu command, grouped by menu. A key another command uses asks to Replace (that command loses it) or Cancel; keys macOS or Shark reserve, and keys without ⌘, ⌥ or ⌃ (except function keys), are refused. Changed rows are bold with a reset button; Restore Defaults resets all. Menus and the command palette show the current keys, which also fixes palette labels that showed the wrong key (Desktop, Split View, Copy Path).

### Changed
- Settings: six tabs became four (General, Browsing, Tags, Privacy). Browsing holds the folder, sidebar, tab and preview options, and each optional mouse action sits beside the feature it changes instead of on a separate Mouse tab. The About & Feedback links left Settings; the Help menu has them.

### Fixed
- Folder icons: when a custom folder icon was missing, every folder drawn re-checked four paths on disk on the main thread. The miss is now remembered.
- Recents: every 0.3 s update of the live Spotlight query converted every recently used file on the Mac (often thousands) on the main thread, then rebuilt the list even when nothing visible changed. Recents now reads only the newest 100, and an update that changes nothing is dropped.
- Marquee selection: the 60 Hz auto-scroll timer re-ran the selection hit-test and redrew the box every tick of a drag, even with the pointer still. It now runs only when the grid actually scrolls, and an unchanged box is skipped.
- Sidebar show/hide: each animation frame rebuilt the whole window and toolbar (the toolbar width was window state), rescanned every sidebar row for hover, and redrew the sidebar on any preferences write. Only the Location and Search items now follow the width, hover matching is skipped while the pointer is away, and the sidebar redraws only when a place is switched on or off.
- Selecting: a click redrew every visible icon plus the whole folder view (status bar, scroll tracking, the toolbar's Share button), so clicks lagged in big folders. Each item now has its own selection state and only the cells that change redraw. The gallery filmstrip no longer waits out the double-click interval before selecting.
- Large folders: opening one froze Shark until it finished loading (about 21 s for 50,000 files), because every 1,000 files re-sorted and redrew everything read so far. Updates now come at 1,000, 2,000, 4,000… files and sort an index list instead of copying every row, and plain local folders skip the per-file iCloud lookup. A 50,000-file folder now loads in about 4 s and Shark stays responsive.
- Copying: a file that could not be read (no permission, a disk or network error) was skipped and the copy still reported success; with Replace, the incomplete copy took the original's place. The copy now stops with that error and Replace puts the original back (#4).
- Pasting inside a folder opened through a symbolic link asked to replace a file with itself, and Replace then failed. Such a paste now duplicates (copy) or does nothing (move), and Replace never trashes the item being pasted (#5).
- Renaming: the arrow keys, Home/End and Return now reach the rename box (and the path editor) instead of the hidden file-navigation shortcuts, so the caret moves and Shift+arrows select text.
- Renaming in icon view: dragging inside the rename box selects text instead of starting a file drag.
- Renaming in icon view: a long name's rename box went under the next row's icons, hiding its last line. The grid now draws the box above every cell.
- Icon view: a click on empty space deselected only after the double-click interval, because a separate double-click gesture held every single click. One click handler now reads the click count, so deselecting is immediate and double-click still goes up a folder.
- Icon view: clicking empty space while renaming saves the typed name, as in Finder, instead of discarding it.
- Terminal: the drawer was always dark while its header text followed the system, so in light mode the header was dark on dark. The drawer and the shell's default text and background now use the system text colours and update when the appearance changes.

## [1.0.0-alpha.6] - 2026-11-30

### User Changelog
- **Automatic Updates**: copies from the website or Homebrew now update themselves, after showing what's new and asking first.
- **Search That Goes Deep**: search now covers this folder and everything inside it; one click switches to your whole Mac.
- **Finder Tags**: add, remove and see your real Finder tags as colored dots, create and rename your own, and click one to find everything with it.
- **AirDrop Without Leaving Shark**: click AirDrop in the sidebar for a page that sends dropped or selected files.
- **Copy Progress & Control**: long copies show speed and time left, and can be paused, resumed or cancelled safely.

### Added
- What’s New: after an update, Shark shows a paged sheet once with the release’s highlights, each with a small drawing of the feature (Back, Skip, Next), then a last page listing the smaller additions and fixes. New users see the welcome instead. Help › What’s New in Shark reopens it.
- Right-clicking empty space with nothing selected adds View, Sort By and Group By submenus, as in Finder.
- Updates install themselves with [Sparkle](https://sparkle-project.org) for every copy not from the Mac App Store (DMG or Homebrew): Check for Updates… and the daily check show the release notes, then download, verify (EdDSA) and install the update and relaunch when you agree. The feed is `shark.andronasef.com/appcast.xml`, written by `scripts/package.sh` and published by the release action; the Homebrew cask is marked `auto_updates`. The Mac App Store build is compiled without Sparkle and still only points to the App Store.
- Instant name search: with Full Disk Access, Shark keeps its own index of every file name on the startup disk (built on [Oil Find](https://github.com/oil-oil/oil-find)'s `OilFindCore`, MIT, © Lin Zhihuang, added as a Swift package dependency). Name Only searches in Subfolders and This Mac answer from it, and a Spotlight search that finds nothing falls back to name matches. Package contents are skipped; hidden files follow Show Hidden Files. The index lives in Application Support and FSEvents keep it current between launches. Without Full Disk Access the index never scans, so launch raises no extra privacy prompts and search stays on Spotlight. Oil Find is credited in the About panel and README.
- Smart Folders: View › Save Search as Smart Folder… stores the current deep search (query, scope, Name Only, root folder) in a sidebar section. Opening one re-runs it live; right-click to Rename or Remove, which only touches the saved definition. A missing root folder shows a clear error.
- Group By (None, Kind, Date Modified) in the toolbar Sort/Group popover, in list and icon views. Groups get stable headers; sorting still applies inside each group, and selection, arrow keys and range selection follow the visible order. Date groups: Today, Yesterday, Previous 7 Days, Previous 30 Days, Earlier. The choice is per tab and not remembered after relaunch.
- File and context menus gain AirDrop… (system sharing sheet, enabled only for file selections AirDrop accepts) and Print… (⌘P; PDFs, images and plain-text/source files, one print panel each; other files beep and nothing prints). ⌘P in a text field or terminal still prints that view.
- The app registers file URLs as a Services send type, so Services in the app menu receives the selected files when no text is being edited.
- The toolbar search has a scope menu: This Folder (instant filter, unchanged), Subfolders and This Mac, plus a Name Only switch. ⌥⌘F focuses search with This Mac selected.
- Subfolders and This Mac use Spotlight live, uncapped and ranked by best match; clicking a column header switches to ordinary sorting. The status bar shows Searching… while results stream in, and stale queries are dropped.
- Subfolders on a network or non-indexed volume walks the folder by name, can be stopped by clearing the search, and shows how many items it has checked; contents are not searched there.
- Results show real files: open, Quick Look, Trash and other file actions act on the actual items. Escape, Back or opening a folder leaves the results and returns to the folder you searched from. Paste and New Folder/File are refused while results are shown, so nothing lands in a place you didn't choose.
- Tags are the real Finder tags (the file's tag attribute), so they match Finder and Spotlight. Right-click › Tags toggles the seven standard colors, with a check where every selected item has one; Tags… sets custom names for one or several items. Changes are undoable.
- The Inspector has a Tags row with an edit button; it follows the whole selection.
- Names show up to three tag dots (then +N) in list and column views and below the name in icon and gallery views, with an accessible “Tags: …” label.
- Tag manager: Settings › Tags lists every tag (the seven colors plus custom tags Shark creates or sees on files), saved across launches. Create, rename, recolor, drag to reorder and delete there, or right-click a tag in the sidebar (Rename…, Color, Delete Tag…) or the Tags heading (New Tag…, Manage Tags…). Renaming, recoloring or deleting rewrites the tag on every file Shark finds with it (Spotlight, else Desktop, Documents and Downloads) as one Undo step; delete asks first and says how many files it touches. Right-click › Tags lists all of them and has New Tag…. Color › Custom… picks any color for a tag; it shows in Shark only, since Finder stores just its seven, and follows a rename. Menu color swatches are drawn in their real colors.
- The sidebar has a Tags section (Shark's tag list, in Settings order); choosing one runs a live Spotlight search for that tag. Details view has an optional sortable Tags column, hidden by default (right-click the header to show it); Sort By also offers Tags.

### Added (places, servers, spring loading, iCloud)
- Recents is a virtual list of the last 100 files and folders used, with no time limit: Shark's own history of opened files and visited folders, merged with Spotlight's last-used items (with Spotlight off, recently read files in Desktop, Documents and Downloads). Settings › General › Sidebar Places hides or shows Recents, Applications, Desktop, Documents, Downloads, iCloud Drive and Network.
- Network row and Go › Connect to Server… (⇧⌘K): validates smb/afp/nfs addresses, hands them to macOS, remembers recent servers without credentials.
- Spring loading follows the macOS preference and delay: dragging over folders, sidebar places, tree rows, path segments and tabs opens them; leaving or releasing cancels. Path segments are now drop targets.
- iCloud status badges, Download Now / Remove Download and download-before-open were already in the code; they are now documented. They could not be checked live on the development Mac, which has no iCloud Drive.

- Make Alias (a real macOS alias, "name alias") and, with Option held, Make Symbolic Link in the item and background context menus; one Undo step removes the links. The Option swap was checked only by unit test, not driven live.
- Copies run through the system copy engine with progress, Pause/Resume and Cancel in the status bar and a click-through list. Cancel removes the partial output and keeps the source, earlier items and any Replace victim restored. Verified live copying 12 GB to a second volume (progress, pause held the byte count, cancel left nothing behind); moves across volumes still use the plain move and have no progress.
- The Inspector has Comments (Finder comment attribute, saved on Return, when you click away, or when the selection changes), Locked (the user immutable flag), and Open with: an app picker plus Open and Change All… (confirms, then sets the default app for each selected file type; macOS may ask again). With several items selected it shows count, total size (folders count once their size is known) and kinds, with batch Tags and Open with; Change All… lists each failing file. Comments and Locked were checked live; Change All… and the batch Open with were not driven live.
- Right-click › Quick Actions appears only when it applies: Rotate Left/Right and Convert Image (PNG, JPEG, HEIC, TIFF) for image selections; Create PDF for images and PDFs (pages in selection order, named after the first file); Markup in Preview opens the files in Preview, where you choose Markup (it is a handoff, not a Shark editor). Results are new files beside the originals ("name rotated", then "name rotated 2"), selected afterwards, and Undo removes them. The menu entry was checked live; the actions themselves are covered by unit tests only, because the automation cannot open a SwiftUI submenu.

### Changed
- The Help menu is shorter: Welcome to Shark and All Features are gone, Send Feedback is now Request a Feature / Report a Bug, and Share Shark and Rate Shark sit together below a divider. Developer tools moved to a Debug menu that only development builds have.
- The rate and share prompts are now a short signed note from the developer (photo, a plain request, a handwritten signature) instead of a "100 Fast Hops! 🎉" milestone banner. The signature uses Herr Von Muellerhoff (SIL Open Font License), bundled with the app.
- Make Shark Default no longer stops at "macOS rejected one-click setup" when macOS refuses the folder type (macOS 26). Shark now writes the folder-opening and file-viewer preferences itself, the ones Manual Setup had you paste into Terminal, and says the change applies after a restart. Restore Finder removes them. Whether macOS honors the preference still depends on the macOS version, and the status line shows the real default until it does.
- Clicking AirDrop in the sidebar no longer opens Finder's AirDrop window. It shows an AirDrop page in place of the listing, like Finder's: a drop zone that sends whatever is dropped on it, a Send button for the files that were selected (the selection is cleared so menu commands can't act on hidden files), Choose Files… (a sheet), who may discover this Mac, and Open AirDrop Window. Back returns to the folder. macOS gives apps no list of nearby devices, so the receiver is picked in the system AirDrop sheet. Right-click › Open AirDrop Window keeps the old behavior. AirDrop is now named as Apple names it in Arabic, Spanish, French, Japanese and Simplified Chinese.
- The toolbar search field is wider (up to 220 pt, narrowing to 130 pt in small windows) with a larger magnifier and text.
- Toolbar search (and ⌘F) now looks in the current folder and all its subfolders by default; the magnifier menu offers only that and This Mac, and Escape returns to it. The old This Folder scope stays for existing Smart Folders. Recents and tag views still narrow their own list by name as you type. Search results skip hidden files and anything inside a dot folder unless Show Hidden Files is on.
- AirDrop and Network in the sidebar are not folders: AirDrop opens Shark's AirDrop page and Network opens Connect to Server.

### Fixed
- Copying a large folder starts at once instead of sitting at "Zero KB of Zero KB" while Shark measures it. Until the size is known, progress reads "Preparing…" or the amount copied so far.
- Aliases and symbolic links show their target’s icon with an arrow badge instead of a blank page, and opening one that points to a folder browses into it in Shark instead of handing it to Finder.
- Sidebar hover highlights the row under the pointer again. On macOS 27 the highlight landed about one toolbar height away from the pointer (GitHub #2). The sidebar now matches the pointer against the rows it draws, and moving straight from one row to the next no longer leaves neither lit.
- Changing Appearance in Settings now applies to every window at once, and System Default follows the system again. Before, a window could keep the old light or dark look until Shark was relaunched (GitHub #2 comment).
- Opening a slow folder, such as a large Trash, no longer leaves the previous folder on screen with no sign of work: after 200 ms a loading view appears ("Loading Trash…"), and a large folder fills in 1,000 items at a time with "Loading N of M…" in the status bar. Without Full Disk Access the Trash shows its last listing at once ("Updating…") while Finder, which takes several seconds per call, lists it again.
- Drags that would change nothing (dropped back into their own folder, or a folder onto itself) are declined, so the drag image slides back to the item instead of stopping and disappearing. A sidebar favorite released anywhere but a gap between rows slides back too, and a reordered favorite glides into its new place.
- `scripts/run.sh` no longer hangs when codesign waits on a keychain prompt for the Developer ID key: it gives up after 20 s and signs with the Shark Dev certificate (or ad hoc).
- The Trash opened to "Shark can't read the Trash yet" without Full Disk Access. Shark now asks Finder for the Trash items (Apple Events; macOS asks once for Automation access) and lists them; a 15,000-item Trash takes about 10 s. The Full Disk Access screen appears only when Finder can't be asked either.
- In a narrow window the toolbar path keeps the current folder in view instead of cutting it off after the disk name.
- Choosing a search scope from the search menu keeps the search field focused, so you can keep typing.
- File › Open (⌘O) downloads an iCloud file that is not on this Mac before opening it, as double-click does.
- ⌘P and Services with the terminal focused act on the terminal, not on the selected files.
- Group By no longer reorders items in Columns and Gallery, which show no group headers; grouping applies in Icons and List.
- A Subfolders search on a disk where Spotlight is off or finds nothing now matches names by walking the folder, instead of showing no results.
- Extracting an archive keeps the download's Gatekeeper quarantine flag on the extracted files, as Archive Utility does, so a downloaded app is still checked on first launch.
- Put Back can no longer delete the item it was restoring when the move out of the Trash fails. An item the Trash had renamed ("report 2") is restored directly under its original name, and the step can be undone.
- Put Back ignores a stale Trash record when a different file now has that Trash name, instead of moving the wrong file to the old folder. Records are dropped when an undo or Empty Trash takes the item out of the Trash, and on launch.
- Put Back with Merge no longer sends the emptied folder back to the Trash or leaves an undo step that blocks every older undo. Merging an extracted folder no longer puts its empty staging folder in the Trash.
- Choosing Keep ".txt" when you change an extension gives "report.txt" instead of "report.md.txt", and keeping the extension after typing only the stem no longer adds a do-nothing Undo entry.
- The conflict sheet says "the one you're extracting" or "putting back", and the Undo menu says Undo Extract and Undo Put Back, instead of "moving".
- A failed Replace tells you when the original is still in the Trash and keeps its undo step. A second paste, drop or extract while a conflict sheet is open stops the first transfer instead of leaving it stuck.
- Extraction stages in the system scratch folder instead of a hidden folder beside the archive. Multi-item archives named "payload", "errors.txt" or "listing.txt" extract correctly.
- A failed copy removes only what it made: copies are built under a private name and published with an exclusive rename.
- Empty Trash runs its Finder script on the main thread, and a Finder timeout on a very large Trash no longer reports a failure while Finder keeps emptying.
- Get Info keeps a comment you typed when you click away, change selection or close the panel, and no longer offers Open with or Change All for folders. Print… beeps for files it can't prepare, and combining a locked PDF or a size-less image into a PDF now fails with a message instead of producing an incomplete file.
- Keep Both and copy names no longer split a folder name at a dot ("v1.2 release 2", not "v1 2.2 release").
- Recents and tag views no longer scan your whole home folder when Spotlight is empty or slow. They fall back only when Spotlight returned nothing, and then look only at recently used files in Desktop, Documents and Downloads, off the main thread, saying so in the status bar.
- Recents, tag and Smart Folder views now have a real name in the path bar, tab title and tooltip, toolbar, and Inspector (which asks you to select an item instead of showing the old folder). They no longer show the loading, error or empty-folder states of the folder underneath.
- Dropping files on Recents or Network is refused, dropping on AirDrop shares through AirDrop, and Open in New Tab, Show in Finder and middle-click are off for those rows. Only one sidebar row is highlighted, and a favorite dropped between others lands where you dropped it. Recents and Shared also show in the Folder Tree sidebar.
- Back, Forward and Escape leave search, tag and Recents views. Sort controls work in those views and keep your choice while you type. Typing narrows a tag or Recents view by name. A Smart Folder is deselected once its search changes.
- Moving, trashing, renaming or toggling Show Hidden Files refreshes the open search results. A closed tab stops its search, and a slow Spotlight batch can no longer replace newer results.
- Group by Kind keeps apps and packages out of the Folder group. A failed or abandoned iCloud download stops refreshing, times out after five minutes with a message, and tells you when another operation is still running.
- If tagging fails part way through several items, the items already changed stay undoable. Tag names match without regard to case, so "red" is Red.
- Shark asks for an App Store rating only through the system review sheet, once per prompt, instead of its own rating card plus the review page. Rate Shark in the Help menu still opens the review page when you choose it.
- Help and the website features page now cover tag and Smart Folder clicks, the search scope menu and recent servers, describe the Recents fallback accurately, and no longer promise that Space skips the spring-loading delay.
- Icon cells redraw when only a file's tags or iCloud state change, so tag dots and cloud badges no longer stay stale after Tags or Download Now.
- Right-clicking empty space no longer re-runs file type checks on every selection change, no longer decodes images or downloads cloud-only files to decide on Print and Quick Actions, and reads the Option key when the menu opens.
- Group By in the icon view is one grid: Up and Down move by row within and across groups, rubber-band selection and scrolling to the selected item line up with the group headers.
- Return or F2 in Columns and Gallery no longer turns off arrow keys and type-to-select; renaming starts only where an editor exists (Icons and List).
- VoiceOver reads tags and iCloud state on icon and gallery cells. Tag dots are 7 pt everywhere and no longer appear twice in List when the Tags column is shown; the iCloud badge stops growing past 22 pt.
- Renaming: pasted tabs and line breaks become spaces, spaces around line breaks are trimmed, an editor scrolled out of view is discarded instead of saved, and the List editor selects emoji and accented names correctly.
- Holding a dragged file over a folder in Columns opens it in place even with ⌘ held, instead of opening a new tab.
- Group by Kind gives items with no kind an Other header. App and bundle icons load in the background and refresh when the bundle is replaced.

## [1.0.0-alpha.5] - 2026-11-16

### User Changelog
- **Replace, Keep Both, Skip or Stop**: when a copied or moved file already exists, you choose, with both versions shown side by side.
- **Extract Archives**: right-click a ZIP, 7z, RAR or TAR file to unpack it safely, with Stop and Undo.
- **Put Back & Empty Trash**: restore things you trashed in Shark to where they came from, even after a restart, and empty the Trash safely.
- **Safer Renames**: Shark asks before a rename changes or removes a file extension, so files don't stop opening by accident.
- **Reveal in Shark**: when another app asks the system's file viewer to show a file, Shark opens its folder with the file selected.
- **Accurate Drag Selection**: dragging a selection box in icon view now selects only the items it touches.
- **Real App Icons**: apps and other bundles show their own icon instead of a generic orange box.

### Added
- Renaming a file so its extension changes or is removed now asks Keep “.old” / Use “.new” / Cancel first. Folders, dotfiles, newly added extensions and case-only changes are not asked about.
- Put Back in the Trash context menu for items Shark moved to the Trash, remembered across launches (`trash-records.json` in Application Support). It asks the shared Replace / Keep Both / Skip / Stop question on a name clash, restores a name the Trash changed, leaves items whose folder is gone in the Trash with a message, and offers only Show in Finder for items Shark did not trash.
- Empty Trash… in the Trash folder's menu and on the sidebar Trash row. It confirms that this cannot be undone and asks Finder to empty the Trash; if Automation is denied it offers Show Trash in Finder. Adds the Apple Events entitlement (direct build), a Finder-only temporary exception (App Store build) and `NSAppleEventsUsageDescription`.
- Extract in the context menu for ZIP, TAR (gz, bz2, xz), 7z, RAR, cpio and similar archives. Entries are validated before anything is written, extraction happens in a staging folder, conflicts use the shared Replace / Keep Both / Skip / Stop sheet, Stop cancels cleanly, and Undo removes the result in one step. StuffIt, ZIPX and unreadable archives offer Archive Utility.
- Shark answers Reveal / Select Apple events and reveals files or packages passed to it. It opens the item's folder and selects it, also when Shark was not running. Fixes Shark opening its home folder when set through `NSFileViewer`.
- Name conflicts in paste and drag-and-drop now open one sheet showing the existing and the new item (preview, size, modified date). Choose Replace, Keep Both, Skip or Stop; Apply to all answers the rest, and two folders can be merged. Replace sends the old item to the Trash and Undo restores it; Stop or an error keeps the work already done as one undo step. Keep Both names the new item "name 2", "name 3" and keeps the extension. Links to folders and packages are never merged into.

### Changed
- Pasting or dropping onto an existing name no longer refuses the move; it asks. Duplicate still makes "name copy" items.
- Renaming in icon view shows the whole file name wrapped over up to five centered lines (longer names scroll) instead of cutting it to one line. List and column views keep the single-line field.

### Fixed
- Clicking AirDrop in the sidebar opened the inside of Finder.app as a folder. It now opens the system AirDrop window, and the row is never shown as the current folder.
- The Folder Tree sidebar had no AirDrop or Trash. They now sit directly under the tree in the Folders section, with Empty Trash on the Trash row and keyboard navigation reaching both.
- Opening the Trash without Full Disk Access now explains that macOS keeps it private and offers Open Full Disk Access Settings, Show Shark in Finder and Show Trash in Finder, instead of a generic "Grant Access…" button that could not help.
- The sidebar no longer shows a Tags section. Its color names only typed a word into the filter and "All Tags…" did nothing, so they looked like Finder tags without being them. Arrow-key navigation no longer stops on those rows. Real Finder tags are planned.
- Help, the welcome setup and the website FAQ now say that other apps keep using the macOS Open and Save dialogs even when Shark is your default folder app.
- The selection rectangle in icon view no longer selects icons beside, above or below it; column width, the column cap and cell size are now taken from the real grid layout, and icons that are on screen are decided by their exact frames.
- Apps and other packages show their real system icon in icon, list and column views instead of the generic shipping-box symbol.

## [1.0.0-alpha.4] - 2026-11-05

### User Changelog
- **Dramatically Faster Scrolling**: Fluid, lag-free browsing and rapid arrow navigation in folders with hundreds or thousands of files.
- **Windows-Style Range Selection**: Select continuous files easily using Shift + Click or Shift + Arrow keys in list and grid views.
- **Auto-Scrolling Drag & Drop**: Dragging files near the top or bottom of a folder window now smoothly auto-scrolls through long lists.
- **Enhanced Photo Viewer**: Quickly flip, rotate, copy, zoom, and trash photos directly inside the viewer.
- **Eject External Drives**: Safely unmount USB drives and external volumes right from the sidebar.

### Added
- Mac App Store rating engagement prompt: discreet, non-intrusive floating liquid glass card inviting users of the Mac App Store build to rate Shark after 7 days, 3 active days, and 20 folder navigations. Includes "Maybe Later" (14-day snooze), "Don't ask again" permanent dismissal, maximum 2 presentations lifetime cap, and a "Rate Shark on Mac App Store…" action in the Help menu.
- Share Shark with Friends milestone prompt: celebration card ("100 Fast Hops! 🎉") presented after reaching 100 folder navigations and tab actions, invoking the native macOS Share Sheet, with a 7-day buffer from rating prompts, snooze/dismiss options, and a permanent "Share Shark with Friends…" action in the Help menu.
- Complete localization for engagement prompts across all 8 supported languages (English, Arabic, German, Spanish, French, Japanese, Brazilian Portuguese, and Simplified Chinese).
- Mounted volumes now offer Eject in the Places and Folder Tree context menus, with busy-volume errors and automatic sidebar refresh after mounting or unmounting. Startup and internal system volumes are excluded.
- Open With lists each compatible application with its native app icon.
- Occasional status-bar tips: each folder visit has a 10% chance of showing a localized shortcut reminder. Tips clear on selection or file operations, hide when space is tight, and can be disabled in Settings › General.
- Full-featured Shark Photo Viewer: added horizontal & vertical image flipping, counter-clockwise rotation (⇧⌘R), an interactive zoom presets menu (Fit, 100%, 25%–400%), quick Copy Image to clipboard (⌘C), Open in Default App, Reveal in Finder, Move to Trash (⌘⌫), and dedicated toggle shortcuts for the thumbnail filmstrip (⌘T) and image metadata panel (⌘I), along with a canvas context menu.
- Windows-style range selection: Shift-click and Shift with the Arrow keys select every item from the anchor to the cursor in reading order, in both list and icon views, as Windows File Explorer does (a rectangle comes only from dragging). Command-Shift-click adds the run to the current selection, Shift+Home / Shift+End extend to the first / last item, and plain arrows continue from the last item you reached. Arrows, Home and End read the Shift state themselves and Shift-click reads it from the click, because SwiftUI otherwise ran the plain-arrow shortcut for Shift + Arrow.
- High-Performance Icon Grid Rendering & Smooth Scrolling: removed blocking SwiftUI 120ms animations during rapid arrow navigation, decoupled `IconGridItemView` from `@Bindable NavigationState`, and conformed item views to `@preconcurrency Equatable` to eliminate redundant re-evaluations across hundreds of unchanged cells when updating selections.
- Website: Google Analytics, loaded through Partytown so the tag runs in a web worker instead of slowing the page. The privacy policy has a new "This Website" section explaining what the website (not the app) collects and how to opt out.
- Website: a custom 404 page with links to the home page, features and guides, kept out of search results with `noindex`.
- Website: an HSTS header (`Strict-Transport-Security`) through Cloudflare's `_headers` file.
- Website: a Guides section (`/guides/`) with five articles: a comparison of seven Finder alternatives (prices and features checked against each developer's site), File Explorer features on a Mac, Finder split screen, cutting and pasting files, and opening Terminal in a folder. Each guide ends with an FAQ that is also published as `FAQPage` structured data. Each guide has app screenshots credited, freely licensed photos from Wikimedia Commons, and credited official screenshots of the apps in the Finder alternatives roundup, `Article` and breadcrumb structured data, and appears in the sitemap. Images on the site now ship responsive sizes (`srcset`).
- Website: the Guides index is a grid of cards, each with a Shark screenshot on a tinted panel, a title, a description and a link. The Finder alternatives roundup is a wide featured card. Guides set their card image with `image`, `imageAlt`, `tint` and `order` in the frontmatter.
- Website: a generated `/llms.txt` for AI search tools, built from the guides and the feature catalog. The home FAQ now has `FAQPage` structured data and a "Does Shark replace Finder?" answer.

### Changed
- Expanded status-bar tips from 5 to 93 localized reminders covering navigation, tabs, file actions, previews, terminal, Photo Viewer, settings, and mouse gestures. Photo Viewer tips identify their context; disabled optional tab gestures are not suggested.
- Website: the Shark icon in the header, footer and home page is served as a small WebP at the size it's shown (about 1–7 KB) instead of the 87 KB PNG. The home page title is shorter (55 characters) and the description fits Google's limit.
- Website: the site name in titles, social cards and structured data is now "Shark – File Manager", matching the Mac App Store listing.

### Fixed
- The development app bundler handles both native SwiftPM and Xcode localization resource layouts.
- Regional and script language catalogs now resolve when SwiftPM lowercases their resource directories, preserving Brazilian Portuguese and Simplified Chinese translations in native builds.
- Long names in cascading folder menus use a middle ellipsis with the full path in the tooltip; header and bottom path segments now respect a 180 pt width limit.
- Status bar selection totals now include calculated folder sizes and refresh after each calculation without reselecting the folder.
- Photo Viewer: ⌘C copies the photo on screen. It used to copy the file selected in the folder window, which could be a different photo, and selected text in the info panel copies as text.
- New Photo Viewer and ⌘⇧-click strings are translated in Arabic, German, Spanish, French, Japanese, Brazilian Portuguese and Simplified Chinese; they showed in English before.
- List view now scrolls to keep the selected row on screen when you move with the arrow keys, Shift + Arrow, Home or End. The scroll helper looked for the table inside itself, so it never found it, and it re-scrolled on every redraw. Checked in the running app with a 120-file folder.
- Photo Viewer: Move to Trash removes the photo from the viewer only after the move succeeds. A failed move used to make a photo that was still on disk vanish from the viewer with no message.
- Release builds now include the Firebase config (`GoogleService-Info.plist`, written from the `GOOGLE_SERVICE_INFO_PLIST_BASE64` secret). The file is gitignored, so every CI release since Firebase was added skipped analytics and crash reporting without a warning. A release now fails if the secret is missing.
- Marquee drag selection auto-scroll: dragging near or past the top/bottom viewport bounds in the icon grid now continuously auto-scrolls at 60 FPS and dynamically expands the selection box, enabling seamless multi-file selection across large folders.
- Keyboard downward selection clamping and scroll synchronization: `selectBelowItem` and `selectAboveItem` now clamp to valid folder bounds and synchronize row visibility via AppKit `NSScrollView`, allowing Shift + Arrow range selection to reach incomplete trailing rows and auto-scroll the viewport.
- Context menu in empty folders: right-clicking empty space in an empty folder now reliably presents the directory context menu (New Folder, Terminal, Reveal, etc.).

## [1.0.0-alpha.3] - 2026-10-27

### User Changelog
- **Theme & Appearance Settings**: Choose between System Default, Light, or Dark mode in Settings › General with immediate live preview across all windows and dialogs.
- **Responsive Navigation**: Smoother thumbnail loading and folder browsing that prioritizes what's on screen while scrolling.
- **Polished Command Palette & Menus**: Arrow keys stay focused inside the command palette, and hover previews automatically step aside when right-click menus open.

### Added
- Appearance setting in Settings › General: choose between System Default, Light, and Dark appearance. Applies instantly across all windows, sheets, dialogs, and the Shark Photo Viewer, and persists across launches. Full localization across all 8 supported languages.
- Website dark mode support: automatic matching of system dark mode preference (`prefers-color-scheme: dark`) with zero flash on initial load, a theme toggle in the navigation header, and `localStorage` persistence.

### Changed
- Scrolling: thumbnails load only after scrolling settles, for the cells left on screen; cells keep their plain icon while moving. The icon grid is measured once per frame instead of twice, item frames are tracked only during a marquee drag, and context menus are built when opened rather than for every visible cell. File rows create hover-preview state on first hover, and Date Modified reuses one formatter.
- The command palette retains results and checks paths off the rendering path; tabs render lazily with retained pinned artwork, and batch rename avoids copying the selection on each edit.
- Large drags use indexed ancestor checks and limit custom pile artwork to six items. Mounted rows and tabs share one middle-click event monitor.
- Photo viewers reuse their current image source and metadata; filmstrips use bounded cached thumbnails. A shared permit keeps full-image decoding serial across windows.
- Cascading folder menus load and sort off the main actor, share each popup listing, and prepare artwork in batches while preserving the 500-item cap.
- Thumbnail requests reuse 32-point size steps during zoom, keep valid artwork while replacements load, and avoid repeatedly shifting or filtering the scheduling queue.
- Directory filtering reuses sorted results and indexed selection; refreshes reject stale requests and coalesce filesystem events. Columns reuse the root listing and cancel obsolete loads.
- Folder Tree reuses its row projection, renders rows lazily, and restores remembered expanded descendants after hidden-file refreshes without reading collapsed branches.

### Fixed
- While the command palette is open, the arrow keys (including left and right) move only within the palette; they no longer also change the folder selection behind it.
- Hover previews close when a context menu opens and stay closed until it ends, so a file preview no longer covers the menu.
- Details view: right-clicking a file name now opens the file menu (not the folder menu); the menu is attached to the table row, which also removes per-cell menu setup while scrolling.
- Canceled thumbnail requests release retained queue keys even while renderer slots are occupied; mixed backlogs compact when canceled keys dominate.
- Inspector loads reject canceled results, and closing or changing the target cancels checksum work. Hashing no longer occupies the metadata actor.
- Folder-size results return to the requesting calculator. At most two scans run at once; clearing the cache cancels work and rejects late results.

## [1.0.0-alpha.2] - 2026-10-25

### User Changelog
- **Windows-Style Folder Tree**: Switch between Finder-style Places and an expandable folder tree in the sidebar.
- **Built-in Photo Viewer**: Open images instantly in a full-resolution viewer with thumbnail filmstrip and slideshow mode.
- **Customizable Toolbar**: Add, remove, and reorder toolbar buttons with optional text labels.
- **Interactive Terminal Drawer**: Resize the built-in terminal from its top edge and adjust font sizes with ⌘+ and ⌘-.

### Added
- The toolbar can show icons only or icons with labels (right-click the toolbar).
- View › Sort By, View › Share… and Edit › Find… (⌘F) keep sorting, sharing and filtering available even after their toolbar buttons are removed. ⌘F focuses the toolbar filter, or asks for the filter text when the search field isn't in the toolbar.
- Drag a favorite out of the sidebar and release it to remove the shortcut (the folder stays), as in Finder. Favorites drag as shortcuts, so reordering can never move the folder on disk.
- Sidebar style option: choose between Places (Finder-style Locations and Tags) and Folder Tree (Windows File Explorer-style collapsible folder hierarchy) in Settings › General › Sidebar. The folder tree lazily loads subfolders on demand, auto-reveals parent folders for the active location, supports full keyboard navigation (arrows, Return, Space), drag-and-drop file moves/copies, and item context menus.
- Shark Photo Viewer: a separate window for browsing images, opened from Open in Shark Photo Viewer in the item menu (View Selected Photos browses only the selection) or, if switched on in Settings › Previews, by double-clicking an image. Previous/next follow the folder's filtered and sorted order, with a thumbnail strip, fit and actual-size zoom, pinch/⌘± zoom and pan, view-only rotation, slideshow, full screen, an information line, and animated GIFs. JPEG, PNG, HEIC, TIFF and any other format macOS decodes; missing or damaged files show an explanation instead of failing. Space still opens Quick Look. Gallery view now shows real image previews.
- Item menus now include Open With (applications that can open every selected file, plus Other…), Share…, and a clearly named Shark Preview, grouped for opening, clipboard, renaming, paths and Trash. Opening more than 20 items asks first, and several folders open in separate tabs.
- Customize Toolbar… (also in the View menu): add, remove and reorder toolbar actions with the native macOS customization sheet. The layout is saved for all windows, Restore Defaults is built in, and narrow windows overflow natively.
- Shark is available in English, Arabic, Spanish, French, German, Brazilian Portuguese, Simplified Chinese and Japanese. Settings › General › Language offers System Default or an explicit language; Shark offers to restart right away to apply it (tabs are restored). Arabic text follows its own direction; window layout mirrors when macOS uses a right-to-left interface. File names, paths and the terminal keep their own direction.
- Terminal: ⌘+, ⌘− and ⌘0 change the terminal text size while it is focused (remembered, 8–36 pt), the drawer drags to resize from its top edge, and a shell that exits offers Restart.
- Help › Shark Help lists multi-selection drag, the optional image double-click, selection menus, and the terminal drawer.
- Website: a copyable Homebrew install command (`brew install --cask andronasef/shark/shark`) sits under the download buttons, and the install FAQ mentions it. The App Store review pill is shorter ("In review · day N"). README: download badges (latest release, Homebrew, Mac App Store, total downloads, macOS 14+) and a direct link to the Releases page.
- Shark is now licensed under the Apache License 2.0 (`LICENSE`).
- Website: the Mac App Store button shows how many days the app has been waiting for Apple’s review (since 20 Oct 2026) and previews the App Store Connect status on hover. Added a 1200×630 social share image, Open Graph and Twitter large-card tags, canonical and `SoftwareApplication` structured data, plus a generated `robots.txt` and sitemap (Astro plugins).
- Help › All Features opens the complete website feature catalog. The welcome’s feature step and Shark Help window also link to the full list.
- A three-step first-run welcome introduces Shark, highlights tabs, split panes, Quick Look, and the terminal, and offers optional setup for the default folder app and Full Disk Access. Skip it or reopen it from Help › Welcome to Shark. Settings › General can request Shark as the default folder app or restore Finder, with copyable manual setup commands when macOS rejects the APIs (restart required; availability varies by macOS version); Settings › Privacy links to Full Disk Access. Incoming folders reuse an open pane or open in a new tab, including when reopening Shark’s window. Finder-specific reveal actions still use Finder.
- Project links & feedback: added links to the Shark website (https://shark.andronasef.com/), source repository (https://github.com/andronasef/shark), feedback & feature request board (https://userhq.increasinglabs.com/increasing-labs/shark), and author credits for Andrew Nasef (https://andronasef.com/) across the Help menu, custom About panel, Settings › General, Help window, website navigation and footer, and documentation.
- Tagged releases now also build the sandboxed Mac App Store package and upload it to App Store Connect (skipped until the `APPSTORE_*` secrets are set; uses the notarization Apple ID). The upload lands as a build to select and submit for review; alpha tags upload as new builds of their base version (`v1.0.0-alpha.2` is another 1.0.0 build) numbered by the workflow run number.
- Update alerts: Shark checks for a newer version at launch (at most once a day) and from Shark › Check for Updates…, then offers the update route that matches how it was installed: Download for the DMG, Copy Command (`brew upgrade --cask shark`) for Homebrew, or Open App Store. The alert shows the release notes when the release has them. Skip a version, or turn automatic checks off in Settings › General. Shark never installs updates itself.

### Changed
- Right-click menus now show an icon beside each action (file and folder menus, folder background, tabs, tab groups, sidebar places, path bar, and the terminal's More menu), matching the icons already used in the toolbar's Action menu.
- The terminal no longer follows the folder you browse, which used to clear a partly typed command with Ctrl-U and type `cd` into the prompt. It starts in the active folder, keeps one shell per window across tabs, panes and hiding the drawer, and Use Current Folder now copies a quoted `cd` command to paste when you are ready.
- Closing a window with a running terminal command asks before ending it.
- Hover previews keep the image's whole aspect ratio instead of cropping extreme shapes, decode off the main thread at a bounded size, and cache by file revision and memory use.
- Directory thumbnails load with bounded concurrency, are reused only for the same file revision, size and display scale, cancel when scrolled away, and retry after a transient failure instead of caching a generic icon.
- The Location bar width is measured from the installed toolbar items instead of a fixed allowance.
- Release packaging (`scripts/package.sh`) and `scripts/run.sh` now bundle the localization resources. Menu items such as Undo and Redo use translatable text.
- Full Disk Access setup shows the running Shark app’s exact location and can reveal it in Finder, so development builds and duplicate installations are easier to add. Default-folder errors now distinguish a rejected one-click request from the separate restart-based manual option.
- Drops now follow Finder: they move within a disk and copy to another disk. Hold ⌥ to copy or ⌘ to move. Before, every drop moved, so dragging from an SD card or external drive removed the files from it.
- Every file operation can now be undone: Trash, drag-and-drop, duplicate, new folder and file, batch rename, and Compress join copy, move, and rename. Undoing something Shark created moves it to the Trash; nothing is permanently deleted.
- Multi-item operations (paste, drop, Trash, batch rename, copy) are all-or-nothing: if one item fails, the finished ones are put back. Failures show an alert instead of failing silently or replacing the folder view with an error page.
- Shark has a single window. ⌘N "New Window" is removed: extra windows mirrored the same tabs and panes, and the menus only drove the first one. Use tabs (⌘T) instead.
- Go › Desktop is now ⇧⌘D and Go › Documents ⇧⌘O, matching Finder. ⌥⌘D clashed with the system Dock shortcut.
- Back and Forward also work with ⌘[ and ⌘], as the toolbar tooltips already said. The terminal drawer also toggles with ⌃`, for keyboards where F4 opens Launchpad.
- Locked tabs can no longer be closed with ⌘W or a tab's close button, matching Close Other Tabs.
- The subfolder menu lists at most 500 items, with a final item that opens the folder, so huge folders no longer freeze the menu.
- Calculate Size recalculates on every request instead of showing a stale cached size.
- Removed the unused hardened-runtime exceptions (JIT, unsigned executable memory, disabled library validation) from the Developer ID build, and the `com.apple.security.inherit` entitlement, which is only for helper tools, from the App Store build.
- Refreshed marketing screenshots (README, website, App Store, Product Hunt) in dark mode with fuller demo content: a new tabs-and-split shot, a new terminal shot, and a list-view slide replacing the subfolder slide in the App Store and Product Hunt sets. Both sets have a new macOS-wallpaper style with shorter headlines and come from one generator, `scripts/generate-screenshots.swift`; `generate-producthunt.swift` is removed.

### Fixed
- Hover-preview timing tests wait for observable state with a deadline instead of assuming a busy CI executor resumes tasks within 140 ms. Manual release runs use the corrected hover tests against unchanged tagged app sources and skip repeat App Store uploads unless requested.
- Release CI now uses preinstalled Xcode 27.0 / Swift 6.4 for tests and both package jobs, matching the local toolchain instead of compiling with Xcode 16. The package declares its Swift 6.2 minimum for actor-isolated cleanup. A manual Release action can rebuild an existing tag with repaired CI settings without moving the tag.
- Directory status counts and selected-item summaries now use the chosen app language, including Arabic plurals.
- Reordering favorites by dragging works: the shortcut drag type is now declared in Info.plist, so the sidebar's drop gaps accept it. Releasing a favorite anywhere outside the sidebar removes it reliably.
- Folder Tree names cut off at the end instead of the middle, and nested folders indent slightly less, so deep names stay readable.
- Customize Toolbar names every item again (Location, Path, View, Group, Share, Split, Terminal, Action, Search) using SwiftUI's own labels, without the delegate hack that crashed.
- Photo viewer: a zoomed-in photo no longer spills over the file name, details line and thumbnail strip, and the window no longer shows a focus ring along its top edge.
- ⌘L and ⌘F now move the keyboard into the path field and the search field. Before, they showed or targeted the field but typing went nowhere while the sidebar had focus.
- Toolbar crashes: Shark no longer replaces SwiftUI's toolbar delegate or restyles AppKit's private toolbar and sheet views, which crashed item insertion and broke the Icon and Text layout. Both display modes use native item labels.
- Changing the language no longer restarts Shark without asking (which would end running terminal commands); it offers Restart Now or Later, and the restart waits for the old copy to quit.
- An open hover preview refits when a display is connected, disconnected, or resized.
- The folder-background menu now matches the item menu: with several folders selected, Open gives each its own tab instead of navigating one pane repeatedly. Every action has an icon and a translated label, and Show/Hide Hidden Files reflects the current state.
- Open With no longer looks up every selected file on the main thread when the menu opens (one cached query per file type), is hidden when folders are selected so it can't open them in an app, and says when no app can open all the files.
- Dragging a selected file now moves or copies the whole selection (icons, list, columns), not just one item; dragging an unselected item carries only that item. A batch move that cannot fully roll back after a failure now reports where the remaining items are.
- Terminal keys: with the terminal focused, arrow keys, history, Tab, Ctrl-C/D/Z and ⌘C/⌘V/⌘A go to the shell instead of the file list or file shortcuts, and clicking a file returns the keys to the files. Type-to-select and the other file shortcuts no longer fire in another window.
- Hover previews no longer extend below or beyond the screen: they flip to the other side of the pointer, shrink to fit, and recompute when content finishes loading, on secondary displays, or when displays change.
- Scrolling a large photo folder no longer decodes every image at once.
- A Sendable error in the hover preview thumbnail code that broke the build.
- Keep Navigation and Location together in one toolbar item to prevent independent placement across the sidebar boundary during launch.
- Multi-folder ZIP archives preserve each selected folder and files with the same name inside different folders.
- Undo and redo requests run one at a time; newer file actions invalidate pending redo history, and clearing history cannot be undone by an in-flight completion.
- **Data loss:** Cut (⌘X) and Paste (⌘V) into the same folder permanently deleted the file. Pasting a cut item over an existing name (including one that differs only by case) permanently deleted the existing item. Paste now never overwrites: a cut pasted back into its own folder does nothing, and a move onto an existing name is refused.
- **Data loss:** Undo after copy-pasting into a folder that already had the name deleted the *original* file rather than the "copy 1". Undo now removes exactly the items the copy made, and moves them to the Trash.
- **Data loss:** ⌘Z, ⌘X, ⌘C, ⌘V, ⌘A and ⌘⌫ ran file operations while typing in a text field (rename, search, path bar, command palette) or the terminal. For example, ⌘Z while renaming undid the last file operation, and ⌘⌫ to clear a name moved the file to the Trash. These shortcuts now edit the text, and ⌥←/⌥→/⌘↑ move the cursor instead of navigating.
- Select All followed by Move to Trash also trashed items hidden by the search filter. The selection now only ever contains visible items.
- Copying or moving a folder into itself or one of its subfolders is refused instead of failing halfway or recursing.
- Batch rename checked nothing up front, so a name collision part-way left some files renamed. It now rejects colliding or invalid names (`/`, `:`, `..`, over 255 bytes) before touching anything, supports swapping names, and is undoable.
- Rename and New Folder/File reject names containing `/` or `:` (a name like `../x` used to move the item out of the folder). Case-only renames (`readme` → `README`) work.
- Browsing the home folder (the default) caused a continuous reload loop: the folder watcher reacted to every change anywhere below the folder, and every reload rewrote Shark's own recents file. The watcher now reacts only to the folder's direct contents, and a visit is recorded once per arrival.
- A slow folder (for example on a network share) could replace the contents of a folder opened after it. Late results are now discarded, and navigation no longer loads each folder twice.
- A folder that is slow to list no longer stalls loading in every other pane and tab; listing is also cancelled when you navigate away. Each item needs one `lstat` instead of a full attribute lookup.
- Large folders no longer re-sort on every redraw and keypress; the sorted list is cached until the items, filter or sort change. The filter now ignores accents and case the way Finder search does.
- Shift-click ranges, arrow keys, Space (Quick Look), Share and the Inspector started from an arbitrary selected item. They now start from the last clicked item, and Quick Look and Share use the whole selection. ⌘-click and ⇧-click now work in list view.
- The embedded terminal typed its `cd` into whatever program was running (vim, python, psql). It now follows the folder only while the shell is at its prompt.
- Copy Path › POSIX Quoted Path used double quotes, so a file name containing `$(…)` or backticks ran a command when pasted into a shell. Paths are now single-quoted.
- The folder watcher could use a freed object if a pane closed while an event was being delivered, and raced on its callback.
- Session autosave no longer creates a security-scoped bookmark for every pane on every save, which made `bookmarks.json` grow without limit and slowed launch in the sandboxed build.
- Drag-and-drop no longer forces a move when the source app only allows copying (Safari, Photos, Mail).
- Compressing a large selection no longer blocks other file operations until the archive is done, and a failed archive leaves no partial ZIP behind.
- Compress now handles multiple selected items correctly; ditto previously rejected multiple archive sources.
- Compress can now be stopped: a stop button appears beside "Compressing…" in the status bar, and stopping removes the partial ZIP.
- The status bar's free-space reading and gallery icons no longer do disk or icon work on every redraw.
- Gallery and icon-view items are now VoiceOver buttons with the file name, kind, selection state, and an Open action.
- The terminal view no longer writes model state on every SwiftUI update.
- Removed the unused filter bar and compact list code.

## [1.0.0-alpha.1] - 2026-10-21

### User Changelog
- **Direct DMG Download**: Convenient drag-and-drop installer disk image (`Shark.dmg`) with automated notarization and gatekeeper signing.

### Added
- Releases now include a signed, notarized `Shark-<version>.dmg` installer (drag Shark to Applications) in place of the ZIP, which is no longer published. The Homebrew cask now installs from the DMG.

## [1.0.0-alpha] - 2026-10-20

### User Changelog
- **Dual Pane & Native Tabs**: Browse multiple folders side by side or across tabs with equal-width design and smooth transitions.
- **Rich Hover Previews**: Hover over files to preview images, audio, video, PDF, and text documents in a non-intrusive floating card.
- **Cascading Subfolder Menus**: Hover any folder to explore deep folder structures without leaving your current view.
- **Built-in Terminal**: Press F4 to open an integrated command line synchronized with your active directory.
- **Mouse Gestures**: Double-click empty space to go up a folder, scroll over tabs to switch between them, and use mouse side buttons for back/forward navigation.

### Changed
- Calmer Location breadcrumbs: lighter, thinner separator chevrons, and the current folder is marked once (bold label on a neutral capsule) instead of also getting a blue folder icon.
- The sidebar hides iCloud Drive when it is switched off, as Finder does, instead of showing an item that fails with "Unable to open directory".
- `scripts/run.sh` builds with the InjectionIII flags (`-enable-implicit-dynamic`, `-interposable`) and signs with a stable `Shark Dev` certificate when present, so permission grants survive rebuilds.
- The toolbar Location capsule now starts directly beside Navigation and grows or shrinks with the window to fill the free toolbar space (minimum 160 pt) instead of stopping at 360 pt, so long paths are shown in full.
- Refined sidebar headings with hover feedback, keyboard focus outlines, arrow-key navigation, and temporary expansion during folder drags. Sidebar focus no longer triggers directory navigation shortcuts.
- Favorites now persist custom folders and order, support adding/reordering shortcuts with insertion guides, and offer Show in Finder, Locate Folder, and Remove from Favorites. Missing folders remain visible; removing a shortcut leaves its folder untouched. Ancestor indicators follow the active pane.
- Made sidebar sections collapsible with disclosure arrows, animated expansion, and remembered state; Reduce Motion disables transitions.
- Refined the top path capsule to fit short paths, use one menu chevron per segment, and show a neutral current-folder highlight. Long paths remain scrollable and editable.
- Moved Action after Split and Terminal, immediately before Search.
- Enlarged tabs to 28 pt within a 34 pt strip, increased label and close-button sizes, and added 200 ms open/close transitions with smooth width redistribution. Reduce Motion keeps changes immediate.
- Moved the breadcrumb path from the bottom of each directory pane into a glass Location capsule beside Back/Forward. Ancestor navigation, subfolder menus, path copying, and ⌘L editing remain available for the active pane.
- Corrected the tab strip to use equal-width, centered text tabs across the full available strip; removed unpinned folder icons and the inline Tab Groups control. Tab Groups remain on the add button’s context menu.
- Matched the toolbar and tabs to the supplied reference: capsule controls, captioned groups, a wider search field, and a full-width single-tab pill. Custom chrome uses native Liquid Glass on macOS 26+, with accessibility and older-system fallbacks; Split and Terminal buttons sit beside Action and highlight their active state.
- Matched the Places sidebar to the supplied reference with an inset rounded panel, larger monochrome icons, 32 pt rows, explicit section spacing, and brighter tag colors. Standard places now appear immediately while mounted volumes load.

### Fixed
- Corrected the Location capsule width allowance so it uses the available toolbar space with the sidebar shown or hidden, without pushing navigation into overflow at standard window widths.
- Fixed the toolbar pushing Back/Forward/Up (sidebar hidden) or Terminal/Action/Search (narrower windows) into the `»` overflow menu: the Location capsule is now sized with the real width the other toolbar items use, plus the traffic-light inset when the sidebar is collapsed.
- Fixed Shark freezing and consuming tens of GB of memory when navigating to the disk root (e.g. clicking "Macintosh HD" in the path bar). The path bar now builds its folder chain from path components, which always ends at `/`.
- Back, Forward, Up, and the tab close button now respond to clicks anywhere on the button, not only on the icon.
- Hover previews now show the whole image instead of a zoomed crop, and very tall or wide images (page screenshots, banners) show a square view of their start rather than a thin sliver.
- Long file names in the "Compress" context-menu item are now shortened in the middle, keeping the start and extension, so the menu stays compact.
- Text hover previews no longer fail when the first read ends mid-character, binary files are no longer previewed as text, and edited files no longer show a stale cached preview.
- Folders blocked by macOS privacy protection (e.g. Trash) now explain why and offer a button that opens Full Disk Access settings, instead of only "Try Again".

### Added
- **Firebase Analytics & Crashlytics Telemetry**:
  - Integrated `FirebaseAnalytics` and `FirebaseCrashlytics` from `firebase-ios-sdk` (11.0.0+).
  - Telemetry is enabled by default with independent user controls in Settings › Privacy (`Share anonymous usage statistics` and `Send crash reports`).
  - Privacy-preserving architecture: safe anonymous events only (`app_launch`, `tab_opened`, `tab_closed`, `view_mode_changed`, `split_view_toggled`, `terminal_toggled`). Absolutely no filenames, folder paths, file contents, or shell command arguments are captured.
  - Safe headless and test initialization verifying bundle plist presence before configuring.
  - Automated release `dSYM` symbol extraction via `dsymutil` into `dist/Shark.app.dSYM` during packaging, with optional Crashlytics upload via `scripts/upload-symbols.sh` (`UPLOAD_CRASHLYTICS_SYMBOLS=1`).
- A complete website Features page with a categorized app capability catalog, shared site navigation, and an `AGENTS.md` rule requiring feature changes to update the catalog in the same change.
- An Astro landing page in `website/` with real product screenshots, restrained glass navigation, responsive feature stories, installation FAQs, and free macOS download links.
- A getting-started README with screenshots of tabs and split panes, the terminal drawer, hover previews, and cascading subfolder menus.
- Release preparation: universal app packaging, a tag-triggered Developer ID signing and notarization workflow with checksums, and publishing guidance covering GitHub setup and Mac App Store sandbox prerequisites.
- **Mouse actions** (each can be turned off in Settings › Mouse): double-click empty space in a folder to go up one level (icon and details views); double-click a tab to pin or unpin it; scroll the wheel over the tab strip to cycle tabs; mouse side buttons go back and forward, and ⌃ + side button switches tabs.
- **Shark Help** window (Help › Shark Help, ⌘?) listing what the mouse does in each zone: folder empty space, items, tabs, the tab strip, sidebar and path bar, and anywhere.
- **Subfolder tip**: hovering a folder in the list or icon view now reveals a drop-down arrow (beside the name in the list, in the top-right corner of the icon cell in the icon view). Clicking it opens a cascading menu of everything inside, to any depth; click an item to open it, ⌘-click to open a folder in a new tab, or ⌥-click to copy it (⌘V pastes). It can be turned off in Settings › Previews.
- **Deeper hover previews**: previews now appear in a non-activating floating panel so keyboard focus stays where it was, and the pointer can move into the panel to use its controls. Video and audio play inline with a seek bar (auto-play is optional), animated GIFs animate, images show at full resolution, text shows up to 40 lines with its detected encoding, and Office/iWork/RTF/PDF documents show a thumbnail. New settings: preview only while holding Shift, and auto-play media.
- **Liquid Glass adoption plan**: Documented proposed native Finder-style chrome, macOS 14/15 fallback, accessibility behavior, and visual acceptance checks. Implementation is pending.
- **App Icon**: Shark mascot icon (`Resources/AppIcon.png`), compiled to `AppIcon.icns` into the bundle by `scripts/make-icon.sh` (run automatically by `scripts/run.sh`).
- **Native Finder Design Alignment**:
  - Authentically aligned window layout, navigation bar, and icon grid with macOS Finder.
  - Leading navigation group featuring Back/Forward navigation history buttons alongside the active folder's system icon and title.
  - Flexible center space (`.principal Spacer`) distributing action controls cleanly to the trailing edge of the window toolbar.
  - Discrete popovers for **Path Hierarchy**, **Group & Sort**, and **Action Menu**, replacing default `Menu` items to eliminate AppKit disclosure triangles and button clipping.
  - Segmented View Mode control (`[ ⊞ | ≣ | ☷ | 🗔 ]`) with intrinsic 176pt width and balanced padding to prevent control overlaps.
  - Finder-styled sub-toolbar single-tab capsule displaying centered active folder name and `+` button.
  - macOS Places sidebar structured into *Recents*, *Shared*, *Favorites*, *Locations*, and *Tags*.
- **SwiftTerm Terminal Emulation**:
  - Integrated `SwiftTerm` (`SwiftTermView`) replacing raw text terminal views.
  - Full VT100/xterm ANSI escape sequence rendering, cursor management, and keyboard handling.
  - Bidirectional directory sync between active file browser navigation and the embedded terminal session.
- **Developer Hot Reload**:
  - Integrated `Inject` package for runtime SwiftUI view injection.
  - Added `@ObserveInjection` and `.enableInjection()` across key views (`ContentView`, `PlacesSidebarView`, `DirectoryView`, `IconsGridView`, `TabBarView`).
  - Added standalone development runner [`scripts/dev.sh`](scripts/dev.sh) and python file watcher [`scripts/hot_reload.py`](scripts/hot_reload.py).

### Fixed
- Connected the hover-preview setting and delay to file items in grid, list, column, and gallery views. Leaving an item, renaming, or disabling previews cancels pending previews.
- Stopped directory type-to-select and column navigation from consuming keystrokes while the embedded terminal has focus.
- Restored a visible Up button beside Back and Forward, navigating to the active pane’s parent folder.
- Fixed “Open in Terminal” on folder, background, and breadcrumb menus to explicitly launch Terminal.app rather than Finder. Added “Open in Embedded Terminal” at the clicked directory; files use their parent folder.
- Fixed the Terminal button and F4 failing to redraw the drawer by restoring observation of terminal visibility.
- Fixed split-pane focus: clicking or scrolling either pane now activates it before child controls handle input. Only the active pane registers navigation shortcuts, and inactive column views no longer intercept arrow keys.
- Made middle-click tab closing use the actual pointer position instead of a stale global hover target, scoped to the clicked window and visible tab region.
- Fixed Command + scroll wheel icon resizing by intercepting scroll events within the hovered directory pane without blocking normal clicks or scrolling.
- Fixed top bar overlap where the View segmented control collided with the Path button.
- Fixed duplicated button titles and unwanted `⌵` chevrons drawn by AppKit's `NSMenuToolbarItem`.
- Fixed window toolbar layout packing all items against the left side rather than trailing right.
- Fixed root traversal hanging and `NSTextView` designated initializer crash in earlier terminal integration.

---

## [0.6.0] - 2026-10-13

### Added
- **App Icon**: Shark mascot icon (`Resources/AppIcon.png`), compiled to `AppIcon.icns` into the bundle by `scripts/make-icon.sh` (run automatically by `scripts/run.sh`).
- **File Operations Engine**:
  - New Folder and New File creation with automatic naming collision resolution (`Folder`, `Folder 2`, etc.).
  - Duplicate item functionality (`⌘D`) appending "copy" or incrementing counters.
  - Move to Trash (`⌘⌫`) with system trash integration.
  - Drag-and-drop file movement between split panes and external apps.
  - Batch Rename tool with Find/Replace, Prefix/Suffix, numbering, and case conversions.
  - Real-time directory monitoring via `FSEvents` stream.

---

## [0.5.0] - 2026-10-13

### Added
- **App Icon**: Shark mascot icon (`Resources/AppIcon.png`), compiled to `AppIcon.icns` into the bundle by `scripts/make-icon.sh` (run automatically by `scripts/run.sh`).
- **Information & Metadata Inspector**:
  - Right-side collapsible Inspector panel (`⌥⌘I`).
  - POSIX file permissions display and octal representation (e.g. `0755` / `rwxr-xr-x`).
  - Asynchronous SHA-256 cryptographic checksum calculation with copy-to-clipboard.
  - File size formatting, item count for directories, creation and modification timestamps.

---

## [0.4.0] - 2026-10-13

### Added
- **App Icon**: Shark mascot icon (`Resources/AppIcon.png`), compiled to `AppIcon.icns` into the bundle by `scripts/make-icon.sh` (run automatically by `scripts/run.sh`).
- **Embedded Terminal Drawer**:
  - Collapsible bottom terminal drawer toggled via `F4` or toolbar button.
  - PTY pseudo-terminal session running user shell (`$SHELL`).
  - Directory synchronization tracking file navigation.

---

## [0.3.0] - 2026-10-13

### Added
- **App Icon**: Shark mascot icon (`Resources/AppIcon.png`), compiled to `AppIcon.icns` into the bundle by `scripts/make-icon.sh` (run automatically by `scripts/run.sh`).
- **View Modes & Quick Look**:
  - Icons grid view (`⌘1`), Details list view (`⌘2`), Compact columns (`⌘3`), and Gallery (`⌘4`).
  - Instant live filename filtering (`⌘I`).
  - Quick Look integration with macOS `QLPreviewPanel` on Spacebar press.

---

## [0.2.0] - 2026-10-13

### Added
- **App Icon**: Shark mascot icon (`Resources/AppIcon.png`), compiled to `AppIcon.icns` into the bundle by `scripts/make-icon.sh` (run automatically by `scripts/run.sh`).
- **Dual-Pane Split & Tabbed Browsing**:
  - Split view support (`⇧⌘S`) for dual-pane file management inspired by KDE Dolphin.
  - Tab management (`⌘T` new tab, `⌘W` close tab).

---

## [0.1.0] - 2026-10-13

### Added
- **App Icon**: Shark mascot icon (`Resources/AppIcon.png`), compiled to `AppIcon.icns` into the bundle by `scripts/make-icon.sh` (run automatically by `scripts/run.sh`).
- Initial project foundation in native Swift and SwiftUI.
- Filesystem enumeration, volume detection, and navigation state.
- Standard macOS sidebar places and directory listing.
