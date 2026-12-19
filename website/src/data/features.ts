/**
 * Public inventory of implemented, user-facing Shark capabilities.
 * Keep this catalog current in the same change as app features (see AGENTS.md).
 * Source notes below are for maintainers; they are not rendered on the page.
 */
export interface Feature {
  id: string;
  title: string;
  description: string;
  shortcut?: string;
}

export interface FeatureGroup {
  id: string;
  title: string;
  description: string;
  features: Feature[];
}

export const featureGroups: FeatureGroup[] = [
  // WorkspaceState, SessionStore, TabGroupService, TabItemView, SharkApp.TabCommands.
  {
    id: 'workspace', title: 'Tabs & workspace',
    description: 'Keep your folders together, and your next task close by.',
    features: [
      { id: 'folder-tabs', title: 'Folder tabs', description: 'Open folders in separate tabs, duplicate a tab, and close one, the others, or everything to its right.', shortcut: '⌘T' },
      { id: 'split-panes', title: 'Side-by-side panes', description: 'Browse two locations in one tab. Each pane keeps its own folder and view, and file actions follow the active pane.', shortcut: 'F3' },
      { id: 'tab-organization', title: 'Reorder, pin, lock & color', description: 'Drag tabs into order (the others slide aside as you drag) or move the active tab with Tab › Move Tab Left and Move Tab Right (⌥⇧⌘← / ⌥⇧⌘→), pin frequently used folders, lock a tab so its location stays put and it can’t be closed by accident, and choose a color to distinguish it.' },
      { id: 'reopen-tabs', title: 'Reopen closed tabs', description: 'Bring back a closed tab or choose one from the Recently Closed menu.', shortcut: '⇧⌘T' },
      { id: 'tab-groups', title: 'Saved tab groups', description: 'Save a set of tabs as a named group. Restore it as your workspace or append it to your open tabs.' },
      { id: 'session-restore', title: 'Session restore', description: 'Return to your saved tabs and pane layout when you reopen Shark.' },
      { id: 'tab-navigation', title: 'Keyboard tab switching', description: 'Cycle through tabs with Control-Tab and Control-Shift-Tab, or jump to a tab with Option-Command and a number.' },
    ],
  },
  // NavigationState, CommandPaletteService, RecentFoldersService, PlacesSidebarView, PathBarView.
  {
    id: 'navigation', title: 'Navigation & finding',
    description: 'A direct route to a folder, a file, or the action you need.',
    features: [
      { id: 'editable-path', title: 'Editable folder paths', description: 'Click through ancestor folders in the location bar or type a path to go directly to a location. Long path segments shorten in the middle and reveal their full path on hover. Show or hide the path bar from the View menu.', shortcut: '⌘L' },
      { id: 'folder-history', title: 'Back, forward & up', description: 'Retrace your folder history with Command-[ and Command-] (or Option-Left and Option-Right), or go to the enclosing folder with Command-Up.' },
      { id: 'command-palette', title: 'Command palette', description: 'Find actions, common places, recent and frequent folders, saved tab groups, and paths from one keyboard-driven panel.', shortcut: '⌘K' },
      { id: 'scoped-search', title: 'Search this folder or this Mac', description: 'The toolbar search (⌘F) looks in the current folder and every folder inside it; the magnifier’s menu switches to This Mac (⌥⌘F starts there). Hidden files and anything inside dot folders stay out of results unless Show Hidden Files is on. Spotlight matches names and file contents live, best match first, with a Name Only switch; Escape or Back returns to the folder you searched from. Where Spotlight is off or finds nothing, the folder search walks names instead and says so.' },
      { id: 'name-index', title: 'Instant name search', description: 'When Shark has Full Disk Access, it keeps its own index of every file name on the startup disk, built once and kept current as files change. Name Only searches in Subfolders or This Mac answer from it instantly, and when Spotlight finds nothing Shark shows name matches instead. Package contents are skipped and hidden files follow Show Hidden Files. Powered by Oil Find (github.com/oil-oil/oil-find, MIT).' },
      { id: 'smart-folders', title: 'Smart Folders', description: 'Save a folder or This Mac search from View › Save Search as Smart Folder… and reopen its live results from the sidebar. Rename or remove one from its right-click menu; removing deletes only the saved search.' },
      { id: 'finder-tags', title: 'Finder tags', description: 'Read and write real Finder tags. Right-click › Tags toggles the seven color tags or opens Tags… for custom names, on one item or a whole selection, and Undo reverses it. The Inspector has a Tags row, up to three tag dots (then +N) appear beside or below names, and the Details view has an optional sortable Tags column (hidden until you show it from the header menu). Choosing a tag in the sidebar searches for it with Spotlight.' },
      { id: 'tag-manager', title: 'Tag manager', description: 'Create, rename, recolor, reorder and delete tags in Settings › Tags. Right-click a tag in the sidebar to rename, recolor or delete it, or right-click the Tags heading for New Tag… and Manage Tags…. Renaming, recoloring or deleting a tag also rewrites it on every file Shark finds with it, as one Undo step. Besides Finder’s seven colors, Color › Custom… picks any color, shown in Shark only (Finder keeps the tag’s standard color). Custom tags Shark sees on files join the list, and the item Tags menu lists them all with New Tag….' },
      { id: 'instant-filter', title: 'Instant filtering in Recents and tags', description: 'Typing in the search field while Recents or a tag is open narrows that list by name, ignoring case and accents. Items filtered out leave the selection, so file actions only affect visible items.' },
      { id: 'type-to-select', title: 'Type to select', description: 'Type a filename to move the selection to a matching item without changing the folder.' },
      { id: 'favorites', title: 'Persistent favorites', description: 'Drag folders into Favorites to add them, drag a favorite to reorder it, and release it outside the sidebar to remove the shortcut without touching the folder. Relocate a favorite if its target moves.' },
      { id: 'sidebar-sections', title: 'Collapsible sidebar sections', description: 'Keep the sections you use open. Expansion is remembered, headings support the keyboard, and collapsed sections can open temporarily during a drag.' },
      { id: 'folder-tree', title: 'File Explorer folder tree option', description: 'Switch the sidebar to an expandable folder tree, like Windows File Explorer, in place of Locations, with Network, AirDrop and Trash kept directly under the tree. AirDrop and Network are actions, not folders: AirDrop opens Shark’s AirDrop page and Network opens Connect to Server. Folders load lazily, reveal your active path automatically, and support keyboard and drag-and-drop navigation.' },
      { id: 'recents', title: 'Recents', description: 'Open Recents at the top of the sidebar for the last 100 files and folders you used, newest first, with no time limit: files you opened and folders you visited in Shark, plus what Spotlight saw you use in other apps. It is a virtual list, not a folder, so pasting and new items are refused there. With Spotlight off, Shark adds recently read files from Desktop, Documents, and Downloads, and says so in the status bar.' },
      { id: 'sidebar-places', title: 'Choose your sidebar places', description: 'Show or hide Recents, Applications, Desktop, Documents, Downloads, iCloud Drive, and Network in Settings › Browsing. Favorites, the folder tree, and eject keep working. All are shown by default.' },
      { id: 'spring-loading', title: 'Spring-loaded folders, tabs & path segments', description: 'Hold a drag over a folder, sidebar place, tree row, path segment, or tab and it opens after your system spring-loading delay, so you can reach a deep folder in one drag. Moving away or letting go cancels. Follows the spring-loading settings in macOS.' },
      { id: 'connect-to-server', title: 'Connect to Server', description: 'Choose Go › Connect to Server… (⇧⌘K), or click Network in the sidebar, and enter an address. smb://, afp://, and nfs:// addresses are checked and handed to macOS, which connects and asks for any password itself. In the DMG and Homebrew versions, sftp:// addresses and Host names from your ssh config open inside Shark (see Servers). Recent servers are remembered without credentials; click one to fill in its address.', shortcut: '⇧⌘K' },
      { id: 'icloud-drive', title: 'iCloud Drive status & downloads', description: 'Files in iCloud Drive show a small badge when they are in iCloud only, downloading, uploading, shared or have an error; fully synced files show nothing. Right-click › Download Now or Remove Download, and opening a cloud-only file downloads it first with a Stop button. macOS gives no download percentage, so Shark shows none. Needs iCloud Drive turned on in macOS.' },
      { id: 'aliases-links', title: 'Aliases & symbolic links', description: 'Right-click › Make Alias creates a real macOS alias beside the item, named “name alias” (then “name alias 2”). Hold Option as the menu opens to get Make Symbolic Link instead. The original is never changed, and Undo removes the links. An alias or link shows its target’s icon with an arrow, and opening one that points to a folder browses into it in Shark.' },
      { id: 'copy-progress', title: 'Copy progress, pause & cancel', description: 'A copy that runs longer than about a second shows bytes copied, speed and time left in the status bar. Click it to see every running copy and Pause, Resume or Cancel each one while you keep browsing. Cancel removes the half-written file and never touches the original. Moves on one volume are instant and have no progress.' },
      { id: 'recent-frequent', title: 'Recent & frequent folders', description: 'Revisit your working locations from the Go menu or the command palette.' },
      { id: 'subfolder-menus', title: 'Cascading subfolder menus', description: 'Use the arrow on a hovered folder or path segment to browse nested folders. Contents load asynchronously so browsing can stay responsive on large folders. Long names are shortened in the middle, with the full path available on hover. Click to open, Command-click a folder for a new tab, or Option-click to copy. Switch the hovered-folder arrow off in Settings › Browsing.' },
      { id: 'local-volumes', title: 'Local folders & mounted volumes', description: 'Browse your Mac and volumes mounted in macOS from the sidebar. Right-click an ejectable, external, or network volume in Places or Folder Tree to eject it. Busy-volume failures are reported, and the sidebar updates when volumes mount or unmount. In the DMG and Homebrew versions, SFTP servers have their own Servers section in the sidebar. Shark has no cloud-account client.' },
    ],
  },
  // ViewMode, DetailsTableView, MillerColumnsView, IconsGridView, GalleryView, NavigationState.
  {
    id: 'views', title: 'Views & organization',
    description: 'See your files in the form that makes the most sense.',
    features: [
      { id: 'icon-view', title: 'Icon view', description: 'Browse a grid of folders and file thumbnails with adjustable icon sizes and drag selection. Apps and other bundles show their own icons.', shortcut: '⌘1' },
      { id: 'custom-folder-icons', title: 'Custom folder icons', description: 'Right-click one or more folders › Customize Icon… to pick a folder color and a symbol or emoji. The icon is saved on the folder itself, so Finder shows it too, and Reset to Default removes it. Folders that already have a custom icon from Finder or another app show it in every view.' },
      { id: 'list-view', title: 'List view', description: 'Compare names, modified dates, sizes, kinds, and permissions in a sortable details table. Command-click toggles items and Shift-click selects a range from the last clicked item. The list scrolls to keep the selected row on screen as you move with the arrow keys.', shortcut: '⌘2' },
      { id: 'column-view', title: 'Column view', description: 'Follow a folder hierarchy across cascading columns, with arrow-key navigation, a preview, and file details at the end.', shortcut: '⌘3' },
      { id: 'gallery-view', title: 'Gallery view', description: 'Give the selected file a large preview, with real image previews, while keeping a thumbnail strip in reach. Files without a preview show their icon.', shortcut: '⌘4' },
      { id: 'default-view', title: 'Default view for new tabs', description: 'Settings › Browsing › Default View Mode picks the view every new tab and split pane opens in, server folders included. Tabs restored at launch and duplicated tabs keep their own view. View › Use as Defaults also sets it, together with sort order, icon size, and grouping.' },
      { id: 'icon-zoom', title: 'Adjustable icon zoom', description: 'Make icons larger or smaller with Command-plus, Command-minus, or Command-scroll. Command-0 restores the default size.' },
      { id: 'sorting', title: 'Sorting controls', description: 'Sort by name, modified date, size, kind, or permissions from the toolbar or View › Sort By, and switch between ascending and descending order.' },
      { id: 'group-by', title: 'Group By', description: 'Group a folder by Kind or Date Modified from the toolbar popover, in list and icon views. Headers stay put, sorting still works inside each group, and selection follows the visible order. Choose None to restore the normal order; the choice is remembered for each folder.' },
      { id: 'per-folder-views', title: 'Per-folder view settings', description: 'Each folder remembers its own view mode, sort order, icon size, and Group By, on your Mac and on servers, and keeps them after a relaunch. Folders you never changed use your defaults. Search, tags, Recents, and AirDrop are never saved, and renaming or moving a folder in Shark carries its settings along. View › Use as Defaults makes the current view the default; Settings › Browsing › Apply to All Folders… resets every folder after asking.' },
      { id: 'hidden-files', title: 'Hidden files & dotfiles', description: 'Show or hide dotfiles and other hidden items in the folder you are browsing. Settings › Browsing can show hidden files in every new tab and pane by default.', shortcut: '⇧⌘.' },
      { id: 'live-updates', title: 'Live folder updates', description: 'The file list updates as the contents of the folder change.' },
      { id: 'status-tips', title: 'Occasional shortcut tips', description: 'Each folder visit has a one-in-ten chance of showing one of 93 tips in spare status-bar space, translated into all eight app languages. Tips cover shortcuts, mouse gestures, tabs, file actions, previews, terminal, Photo Viewer, and settings; optional tab gestures respect your mouse settings. Selecting files or starting an operation clears it. Turn tips off in Settings › General.' },
      { id: 'status-bar', title: 'Folder & selection status', description: 'See item counts, filtered results, the selected items’ total size (including calculated folder sizes), and available disk space in the status bar. The selection size reads Calculating… while a selected folder is being measured.' },
    ],
  },
  // HoverPreviewService, FileHoverPreview, HoverPreviewPanel, SettingsView.previewsTab, ContentView.
  {
    id: 'previews', title: 'Previews & Quick Look',
    description: 'Look inside a file before you decide what comes next.',
    features: [
      { id: 'quick-look', title: 'macOS Quick Look', description: 'Preview selected files using the Mac’s built-in Quick Look.', shortcut: 'Space' },
      { id: 'image-previews', title: 'Image & animated image previews', description: 'Hover over an image to see it, with its full aspect ratio, in a floating preview, including animated images. The preview stays inside the usable area of the screen you are on, flipping to the other side of the pointer or shrinking when needed, and still works when it extends past the Shark window.' },
      { id: 'text-previews', title: 'Text file previews', description: 'Read up to 40 lines of a text file on hover, with support for UTF-8, UTF-16, and Latin-1 text.' },
      { id: 'document-previews', title: 'Document thumbnails', description: 'See available document thumbnails, including PDF, Office, iWork, and RTF files.' },
      { id: 'media-previews', title: 'Video & audio playback', description: 'Play media in the hover preview with playback and seek controls. Move the pointer into the preview to use them.' },
      { id: 'preview-preferences', title: 'Previews on your terms', description: 'Adjust the hover delay, require holding Shift, choose media autoplay, or switch hover previews off in Settings.' },
    ],
  },
  // FileOperationsService, FileClipboardService, FileUndoService, BatchRenameSheet, DirectoryView.
  {
    id: 'file-operations', title: 'Everyday file operations',
    description: 'The familiar essentials, with room for the bigger jobs.',
    features: [
      { id: 'new-items', title: 'New folders & files', description: 'Create a folder or a new file directly in the location you are browsing. Command-Shift-N creates a folder.' },
      { id: 'clipboard', title: 'Cut, copy & paste', description: 'Use Command-X, Command-C, and Command-V to move or copy files between folders. Cut items are dimmed so you can see what is ready to move. When a name is already taken, a sheet shows both items with their size and date and lets you Replace, Keep Both, Skip, or Stop, with Apply to all for the rest and Merge for two folders. In text fields, these keys edit the text as usual.' },
      { id: 'drag-drop', title: 'Drag & drop', description: 'Drag a selected item to carry the whole selection, or drag an unselected item to move just that one. Drop onto folders, the folder background, sidebar places, path bar segments, or the other pane. Like Finder, a drop moves within a disk and copies to another disk. Hold Option to copy or Command to move. A name that already exists asks you the same Replace, Keep Both, Skip, or Stop question as paste. A move that cannot finish tells you what was done, and Undo reverses it.' },
      { id: 'rename', title: 'Inline rename', description: 'Change a file or folder name in place. In icon view the whole name wraps over several lines while you edit it.', shortcut: 'F2' },
      { id: 'batch-rename', title: 'Batch rename with a preview', description: 'Find and replace text, add a prefix or suffix, or apply sequential numbering to a selection. Review the new names before applying them. Shark renames all items or none, and refuses names that collide or contain “/” or “:”.' },
      { id: 'duplicate', title: 'Duplicate files', description: 'Create another copy of selected items in the same folder.' },
      { id: 'compress', title: 'ZIP compression', description: 'Create a ZIP archive from the selected files and folders. Stop a long one from the status bar.' },
      { id: 'extension-warning', title: 'Extension change warning', description: 'Renaming a file so its extension changes or disappears asks first: keep the existing extension, use the new one, or cancel. Folders, dotfiles, adding an extension to a file that had none, and case-only changes do not ask.' },
      { id: 'trash', title: 'Move to Trash', description: 'Send selected items to the macOS Trash.', shortcut: '⌘⌫' },
      { id: 'extract', title: 'Extract archives', description: 'Extract ZIP, TAR, 7z, RAR and similar archives from the context menu. Shark checks every path first and refuses entries that would write outside the destination. One top-level item lands next to the archive; several go into a folder named after it. Name conflicts use the same Replace, Keep Both, Skip or Stop choices, and Undo removes the result in one step. Formats Shark cannot read, such as StuffIt or encrypted archives, can be handed to Archive Utility. Stop a long one from the status bar.' },
      { id: 'put-back', title: 'Put Back & Empty Trash', description: 'In the Trash, right-click an item Shark moved there and choose Put Back to return it to its original folder, even after relaunching Shark. Name clashes use the Replace, Keep Both, Skip or Stop choices, and an item whose folder is gone stays in the Trash with an explanation. Items Shark did not trash show only Show in Finder, because Shark does not guess where they came from. Empty Trash (Trash context menu or the Trash row in the sidebar) confirms that it cannot be undone. In the DMG and Homebrew versions it asks Finder to do it; if macOS Automation access is denied, Shark offers Show Trash in Finder. Without Full Disk Access, those versions ask Finder for the Trash contents (macOS asks once to let Shark control Finder), so the Trash still opens. A large Trash shows a loading message instead of the folder you came from, and the next time it opens Shark shows the last listing at once while Finder checks it; only if that is denied too does Shark explain why and offer the Full Disk Access settings or Show Trash in Finder. The Mac App Store version does not control Finder: choose Grant Access… once to let Shark open the Trash folder, and Empty Trash then deletes its items itself; Show Trash in Finder is always offered.' },
      { id: 'undo-redo', title: 'Undo & redo', description: 'Undo and redo moves, copies, duplicates, new folders and files, renames (including batch renames), ZIP archives, extractions, and Trash with Command-Z and Command-Shift-Z. Undoing a copy moves the copy to the Trash, and undoing a Replace brings the old item back from the Trash.' },
      { id: 'copy-path', title: 'Copy file & folder paths', description: 'Copy a full, relative, or quoted path from the item menu, or copy the active tab’s folder path.' },
      { id: 'show-in-finder', title: 'Show in Finder', description: 'Reveal selected items or a sidebar favorite in Finder whenever you want to switch to the system file browser.' },
      { id: 'sharing', title: 'Native sharing', description: 'Send selected files through the macOS sharing menu using the Share button or Share… in the item menu.' },
      { id: 'open-with', title: 'Open With', description: 'Right-click files and choose Open With to pick any application that can open every selected file, with native app icons beside the names, or choose Other… to browse. Opening more than 20 items at once asks for confirmation first, and opening several folders gives each its own tab.' },
      { id: 'context-menus', title: 'Context-sensitive menus', description: 'Right-click an item to act on it, or on part of a selection to act on the whole selection. Menus are grouped for opening, previews, clipboard, renaming, paths, and Trash, each action has an icon, and the title and count match what the action will affect.' },
    ],
  },
  // SFTPService, SFTPConnections, SFTPTransfers, RemoteEditCache, ServersSidebarSection. All of it is
  // `#if Sparkle` only (DMG and Homebrew); the Mac App Store build compiles none of it. Describe only shipped behavior.
  {
    id: 'servers', title: 'Servers (SFTP)',
    description: 'Work in the DMG and Homebrew versions only. The Mac App Store version does not include server connections, because its sandbox cannot run ssh. Shark uses the OpenSSH that comes with macOS.',
    features: [
      { id: 'sftp-connect', title: 'Connect to SFTP servers', description: 'Go › Connect to Server… takes sftp://user@host:port/path, user@host, or a Host name from ~/.ssh/config, offered as suggestions along with your saved servers. It uses the Mac’s own OpenSSH, so your keys, ssh-agent and ssh config work. Passwords, key passphrases and one-time codes are asked in a sheet, and Remember in Keychain saves a password only after it worked. A new server’s key fingerprint is shown once for you to trust; a changed key is refused.', shortcut: '⇧⌘K' },
      { id: 'sftp-browse', title: 'Browse a server like a folder', description: 'Connect to Server opens a server in a new tab, or in the active pane when the tab is split. It works in split panes, all four views, the path bar, back and forward, sorting and the filter. Every folder is read fresh from the server, and Reload reads it again. Server folders show no thumbnails or hover previews, and tabs reopen on the same server folder when you relaunch. An idle connection stays open for an hour after its last use, so coming back from local folders asks for no password again.' },
      { id: 'sftp-transfers', title: 'Copy, move & drag to and from servers', description: 'Copy and paste, or drag, between a Mac pane and a server pane, folders included, keeping dates and permissions. Cut and paste, or Command-drag, moves; drag inside one server moves there, and Option-drag copies. Drag a server file onto a Finder window to download it. The Transfers list shows progress with Cancel and Retry, runs two at a time per server, and asks about name clashes.' },
      { id: 'sftp-edit', title: 'Open & edit server files', description: 'Opening a server file downloads a copy into its default app, and each save uploads it back. If the server copy changed meanwhile, Shark asks before overwriting and keeps the server copy by default. Changes that could not be sent wait with Retry, Show Copy and Discard, and quitting warns you first.' },
      { id: 'sftp-quick-look', title: 'Quick Look on servers', description: 'Space previews a server file up to 50 MB. Space again or Esc cancels while it downloads. Larger files show a short note in the status bar to open them instead.', shortcut: 'Space' },
      { id: 'sftp-sidebar', title: 'Servers in the sidebar', description: 'Every server folder you connect to gets its own row in the sidebar (named folder — host when one server has several) and shows its connection state. Right-click a server folder, or the background of a server pane, and choose Add to Sidebar to save it there. Click one to open it, Command-click or middle-click to open it in a new tab, and click the eject button to disconnect; Shark asks first if files are still copying. Right-click for Open in New Tab, Connect, Disconnect and Remove from Servers, which deletes the saved password only with the last row of that server. Go › Disconnect from Server does the same from the menu.' },
      { id: 'sftp-file-ops', title: 'Rename, new folder & delete on servers', description: 'Rename and New Folder work on servers. Servers have no Trash, so Delete Permanently always asks first and cannot be undone, and links are removed without touching what they point to. Actions that cannot work on a server are hidden from the menus.', shortcut: '⌘⌫' },
      { id: 'sftp-terminal-inspector', title: 'Terminal, Inspector & search on servers', description: 'Open in Terminal starts an ssh session in that folder over the already open connection. The Inspector shows the name, kind, size, date and permissions of a server item, and search filters the folder on screen.' },
    ],
  },
  // TerminalDrawerView, PTYSession, TerminalSessionManager, InspectorPanelView, FileMetadataService.
  {
    id: 'terminal-inspector', title: 'Terminal & inspection',
    description: 'Work with your files, and see what is behind them.',
    features: [
      { id: 'terminal-drawer', title: 'Built-in terminal', description: 'Open a real interactive terminal beneath your files and type into it as you would in Terminal: history, line editing, Tab completion, Control-C/D/Z, selection, copy and paste, and full-screen programs. Opening it focuses the shell and clicking a file returns the keys to the file list. Drag its top edge to resize it. Control-` also toggles it, for keyboards where F4 opens Launchpad.', shortcut: 'F4' },
      { id: 'terminal-sync', title: 'One shell per window', description: 'Hiding the drawer, changing tabs, or switching panes keeps the same shell, running command, and scrollback. It starts in the folder you were browsing and browsing never types into it. Use Current Folder copies a quoted cd command to paste when you are ready, so partly typed input and running programs are never disturbed. Restart or terminate the shell from the drawer menu; closing a window with a running command asks first.' },
      { id: 'terminal-text-size', title: 'Terminal text size', description: 'With the terminal focused, Command-plus, Command-minus, and Command-0 change only the terminal text. The size is remembered.' },
      { id: 'external-terminal', title: 'Open in Terminal', description: 'Open the chosen folder in macOS Terminal, or choose Open in Embedded Terminal to work inside Shark.' },
      { id: 'file-inspector', title: 'File inspector', description: 'Inspect the selected item’s location, size, dates, kind, and owner, group, and POSIX permissions.', shortcut: '⌥⌘I' },
      { id: 'image-pdf-quick-actions', title: 'Image & PDF quick actions', description: 'Right-click › Quick Actions rotates or converts images (PNG, JPEG, HEIC, TIFF) and creates one PDF from images and PDFs, always as new files beside the originals. Markup in Preview opens the files in Preview, where you choose Markup. Entries appear only for selections they apply to.' },
      { id: 'get-info-edit', title: 'Comments, Locked & Open with', description: 'The inspector edits the Finder comment, locks or unlocks a file, and lists the apps that can open it. Open launches the chosen app; Change All… makes it the default for that file type after you confirm. With several items selected it shows the count, total size and kinds, with batch tags and Open with.' },
      { id: 'airdrop-print-services', title: 'AirDrop, Print & Services', description: 'View › AirDrop… sends the selected files through the system AirDrop sheet (disabled when AirDrop cannot take the selection). Click AirDrop in the sidebar for an in-app AirDrop page, like Finder’s: a drop zone that sends whatever you drop on it, a Send button for the files you had selected, Choose Files…, who can discover this Mac, and Open AirDrop Window. Drop files on the AirDrop row to send them straight away; right-click it to open the AirDrop window. File › Print… (⌘P) prints selected PDFs, images and text files through the system print panel. The system Services menu receives the selected files.', shortcut: '⌘P' },
      { id: 'image-dimensions', title: 'Image dimensions', description: 'Check the pixel dimensions of supported images in the inspector.' },
      { id: 'folder-sizes', title: 'On-demand folder sizes', description: 'Calculate the size of a folder from its context menu, or of every folder in the current location from the command palette. A small window shows the running total and item count, including the contents of apps and other packages, with Cancel while it counts and Done when it finishes. The List view’s Size column and the status bar show the result.' },
      { id: 'checksums', title: 'SHA-256 checksums', description: 'Calculate a file’s SHA-256 checksum on demand and copy the result.' },
    ],
  },
  // MouseHelp.zones in HelpView.swift is authoritative for bindings; MouseSettings.swift owns switches.
  {
    id: 'mouse', title: 'Mouse & trackpad',
    description: 'Useful shortcuts wherever your pointer happens to be.',
    features: [
      { id: 'empty-space', title: 'Folder background actions & context menu', description: 'Click empty space to clear the selection, right-click anywhere in empty space or empty folders for folder actions (New Folder, New File, Paste, Get Info) and, with nothing selected, View, Sort By and Group By submenus, drag a selection rectangle with automatic viewport scrolling, or double-click empty space to go up one level.' },
      { id: 'item-actions', title: 'Open & act on items', description: 'Double-click to open a file or folder, and right-click for item actions. Right-click the folder background for creation, paste, reload, terminal, hidden-file, and path actions.' },
      { id: 'keyboard-range-selection', title: 'Windows-style range selection', description: 'Shift-click or Shift with the Arrow keys selects every item from the anchor to the cursor in reading order, in list and icon views, as in Windows File Explorer. Shift-Home and Shift-End extend to the first or last item, and Command-Shift-click adds the run to the current selection.' },
      { id: 'middle-click', title: 'Middle-click navigation', description: 'Middle-click a folder, sidebar place, or path segment to open it in a new tab (Recents, AirDrop, and Network are not folders, so they do nothing). Middle-click a tab to close it.' },
      { id: 'tab-mouse', title: 'Tab gestures', description: 'Click to switch, double-click to pin or unpin, drag to reorder, and right-click for tab actions. Right-click the plus button for Tab Groups.' },
      { id: 'wheel-tabs', title: 'Scroll through tabs', description: 'Scroll the wheel over the tab strip: down selects the next tab, up selects the previous one.' },
      { id: 'side-buttons', title: 'Mouse side buttons', description: 'Use back and forward buttons for folder history. Hold Control to switch to the previous or next tab instead.' },
      { id: 'path-mouse', title: 'Path bar shortcuts', description: 'Command-click an ancestor path segment to open it in a new tab, or click its arrow to browse subfolders.' },
      { id: 'mouse-preferences', title: 'Optional gestures & in-app help', description: 'Switch optional background, tab, wheel, and side-button actions on or off in Settings › Browsing, next to the feature each one changes. Help › Shark Help lists the bindings by pointer location.' },
    ],
  },
  // PhotoViewerWindowController, PhotoViewerState, PhotoViewerView, PhotoImageDecoder, FileThumbnailView.
  {
    id: 'photo-viewer', title: 'Photo viewer',
    description: 'Browse a folder of pictures without leaving Shark.',
    features: [
      { id: 'photo-viewer-window', title: 'Shark Photo Viewer', description: 'Open images in a dedicated window from Open in Shark Photo Viewer in the item menu, or turn on Settings › Browsing › Open images in Shark Photo Viewer on double-click. Space still opens Quick Look.' },
      { id: 'photo-browsing', title: 'Browse a folder or a selection', description: 'Move between photos in the folder’s current filter and sort order with the arrow keys or the thumbnail strip, or choose View Selected Photos to browse only the selected images. The viewer keeps the list it was opened with and shows the file name and position.' },
      { id: 'photo-zoom', title: 'Fit, actual size, zoom presets & flip', description: 'Fit the photo to the window, show one image pixel per display pixel, choose presets from 25% to 400%, zoom with Command-plus, Command-minus, or pinch, and drag to pan. Rotate clockwise (⌘R) or counter-clockwise (⇧⌘R), flip horizontally or vertically, and reset transformations.' },
      { id: 'photo-actions', title: 'Copy, external apps & trash', description: 'Copy the image to the clipboard with Command-C (select text in the info panel first and Command-C copies that text instead), open in default app, show in Finder, or move the photo to Trash with Command-Delete. If the Trash move fails, the photo stays in the viewer and you see why. Toggle the thumbnail filmstrip (⌘T) and image metadata panel (⌘I) to maximize viewing space.' },
      { id: 'photo-slideshow', title: 'Slideshow & full screen', description: 'Play a slideshow that stops at the last photo, when you interact, or when the window loses focus, and view in full screen. Escape leaves full screen first, then closes the viewer.' },
      { id: 'photo-formats', title: 'Formats & metadata', description: 'View JPEG, PNG, HEIC, TIFF, animated GIF, and other formats macOS can decode, with orientation respected and a details line for pixel size, format, file size, camera model, and capture date when available. Missing or damaged files show an explanation and let you move on.' },
    ],
  },
  // SharkSettings, SettingsView, FinderChromeView, SecurityScopedBookmarkManager, DirectoryStateViews, UpdateChecker.
  // Omit startup/view-default and tab-preference controls until their stored settings drive app behavior.
  {
    id: 'mac-settings', title: 'Mac appearance & preferences',
    description: 'A native place for your files, with the choices left to you.',
    features: [
      { id: 'welcome-setup', title: 'A short welcome & optional setup', description: 'A three-step first-run welcome introduces Shark and its everyday tools, then offers optional default-folder-app and Full Disk Access setup. Skip it anytime. After an update, a short What’s New sheet pages through the release’s top highlights, each with a small picture of the feature, then lists the smaller additions and fixes, once; reopen it from Help › What’s New in Shark. Full Disk Access must be enabled manually in System Settings; the same guidance is available in Settings › Privacy. Setup shows the running app’s exact location and can reveal it in Finder to help you add the correct copy.' },
      { id: 'default-folder-app', title: 'Default folder app setup', description: 'Request Shark as your default folder app, or restore Finder, in Settings › General. If macOS rejects the change, Shark sets the folder-opening preference for you and it applies after you restart your Mac (it may not work on every macOS version); copyable manual commands are also available. Folders sent to Shark reuse a matching open pane or open in a new tab, bringing its window back if needed. Reveal requests Shark receives (for example from the system file viewer setting) open the item’s folder with the item selected, even from a cold start. Other apps keep using the macOS Open and Save dialogs, which Shark does not replace.' },
      { id: 'native-materials', title: 'Native Mac materials', description: 'Liquid Glass chrome on macOS 26, with system material fallbacks on macOS 14 and 15. Translucency can be turned off in Settings.' },
      { id: 'toolbar-customization', title: 'Customizable toolbar', description: 'Choose View › Customize Toolbar… (or right-click the toolbar) to add, remove, and reorder actions or return to the default set. Right-click the toolbar to show icons only or icons with labels. The layout is remembered for all windows, and the location bar adapts to the space left. Removed actions stay available from the menus and shortcuts.' },
      { id: 'custom-shortcuts', title: 'Custom keyboard shortcuts', description: 'Change or clear the key for any menu command in Settings › Shortcuts, grouped by menu. Click a shortcut and press the new keys; Delete clears it and Escape cancels. A key another command uses asks before moving it there; keys macOS reserves are refused. Changed rows are marked and each can be reset, or Restore Defaults resets all. The menus and command palette show your keys right away.' },
      { id: 'languages', title: 'Eight languages', description: 'Use Shark in English, Arabic, Spanish, French, German, Brazilian Portuguese, Simplified Chinese, or Japanese. Choose System Default or a language in Settings › General; Shark offers to restart right away to apply it, restoring your tabs. Arabic text follows its own direction; window layout mirrors when macOS uses a right-to-left interface. File names, paths, and the terminal keep their own direction.' },
      { id: 'appearance', title: 'Light & dark appearance', description: 'The app follows your Mac’s appearance and uses native controls and system colors.' },
      { id: 'accessibility', title: 'Accessible controls & motion', description: 'Labeled controls, keyboard navigation, and support for Reduce Motion, Reduce Transparency, and increased contrast.' },
      { id: 'folder-permissions', title: 'macOS folder access', description: 'Grant access to protected folders when macOS asks. When privacy settings block a location, Shark offers guidance and a route to the relevant settings.' },
      { id: 'privacy-telemetry', title: 'Privacy & diagnostics', description: 'Anonymous usage statistics and crash reporting are on by default and can be independently turned off in Settings › Privacy. File names, folder paths, and terminal commands are never collected.' },
      { id: 'auto-updates', title: 'Automatic updates', description: 'Shark checks for a new version once a day and from Shark › Check for Updates…. Installs from the DMG or Homebrew show the release notes, then download, verify and install the update and relaunch when you agree, or let you skip that version. Mac App Store installs get an alert that opens the App Store. Turn automatic checks off in Settings › General.' },
      { id: 'about-feedback', title: 'Help, website & feedback', description: 'Open the complete feature catalog from the welcome’s feature step or Shark Help. The Help menu reaches the website, source repository, Share Shark with Friends, Request a Feature / Report a Bug, and author details; the Mac App Store version also offers Rate Shark. The About panel links to the same places.' },
    ],
  },
];
