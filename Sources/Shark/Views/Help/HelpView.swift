import SwiftUI

/// One mouse gesture and what it does.
struct HelpBinding: Identifiable {
    let gesture: String
    let action: String
    var id: String { gesture + action }
}

/// A place the pointer can be. The same gesture does different things in different zones.
struct HelpZone: Identifiable {
    let title: String
    let summary: String
    let bindings: [HelpBinding]
    var id: String { title }
}

/// The single source of truth for what the mouse does. Update this whenever a binding changes.
enum MouseHelp {
    /// Dragging to, from and inside a server. SFTP is only in the direct download, so the App Store build lists none.
    static let serverDragBindings: [HelpBinding] = {
#if Sparkle
        [
            HelpBinding(gesture: L10n.text("Drag to or from a server"), action: L10n.text("Upload or download a copy. Hold ⌘ to move instead.")),
            HelpBinding(gesture: L10n.text("Drag inside a server"), action: L10n.text("Move it on the server. Hold ⌥ to copy.")),
            HelpBinding(gesture: L10n.text("Drag server items to Finder or another app"), action: L10n.text("Download a copy there when you let go. The originals stay on the server.")),
        ]
#else
        []
#endif
    }()

    /// Saved servers in the sidebar. They only exist in the direct download, so the App Store build lists none.
    static let serverSidebarBindings: [HelpBinding] = {
#if Sparkle
        [
            HelpBinding(gesture: L10n.text("Click a server"), action: L10n.text("Open it in this pane, connecting first if needed.")),
            HelpBinding(gesture: L10n.text("Middle-click or ⌘-click a server"), action: L10n.text("Open it in a new tab.")),
            HelpBinding(gesture: L10n.text("Click the eject button beside a server"), action: L10n.text("Disconnect. If files are still copying, Shark asks first.")),
            HelpBinding(gesture: L10n.text("Right-click a server"), action: L10n.text("Open in New Tab, Connect, Disconnect, or Remove from Servers (also forgets its saved password).")),
        ]
#else
        []
#endif
    }()

    static let zones: [HelpZone] = [
        HelpZone(
            title: L10n.text("Empty space in a folder"),
            summary: L10n.text("The blank area around and below the files, where nothing is under the pointer."),
            bindings: [
                HelpBinding(gesture: L10n.text("Double-click"), action: L10n.text("Go up one level. Open a folder, look around, double-click blank space to step back out.")),
                HelpBinding(gesture: L10n.text("Click"), action: L10n.text("Clear the selection.")),
                HelpBinding(gesture: L10n.text("Click and drag"), action: L10n.text("Draw a selection rectangle (icon view).")),
                HelpBinding(gesture: L10n.text("Right-click"), action: L10n.text("Folder menu: New Folder/File, Paste, Reload, Show Hidden Files, Open in Terminal, Copy Path. With nothing selected, also View, Sort By and Group By.")),
            ]
        ),
        HelpZone(
            title: L10n.text("A file or folder"),
            summary: L10n.text("Pointing at an item."),
            bindings: [
                HelpBinding(gesture: L10n.text("Click / ⌘-click / ⇧-click"), action: L10n.text("Select an item, toggle an item, or extend the selection from the last clicked item.")),
                HelpBinding(gesture: L10n.text("⌘⇧-click"), action: L10n.text("Add everything from the last clicked item to this one, keeping the current selection.")),
                HelpBinding(gesture: L10n.text("Double-click"), action: L10n.text("Open it.")),
                HelpBinding(gesture: L10n.text("Middle-click a folder"), action: L10n.text("Open it in a new tab.")),
                HelpBinding(gesture: L10n.text("Hover a tile in Disk Usage"), action: L10n.text("Shows its name and size. Bigger tiles take more space.")),
                HelpBinding(gesture: L10n.text("Click a folder's arrow in List"), action: L10n.text("Open it in place, showing its items indented below it; click again to close. → and ← do the same.")),
                HelpBinding(gesture: L10n.text("Right-click a column heading in List"), action: L10n.text("Show or hide the Size, Date Modified, Kind and Tags columns.")),
                HelpBinding(gesture: L10n.text("Hover a folder"), action: L10n.text("A drop-down arrow appears beside its name. Click it to browse everything inside, to any depth.")),
                HelpBinding(gesture: L10n.text("In the subfolder menu"), action: L10n.text("Click opens, ⌘-click opens a folder in a new tab, ⌥-click copies.")),
                HelpBinding(gesture: L10n.text("Hover a file"), action: L10n.text("After a short delay, a preview appears: images, text, video and audio with a seek bar, documents.")),
                HelpBinding(gesture: L10n.text("Hover + Shift"), action: L10n.text("Preview only while Shift is held (turn on in Settings › Browsing).")),
                HelpBinding(gesture: L10n.text("Drag onto a folder"), action: L10n.text("Move it there, or copy it if the folder is on another disk. Hold ⌥ to copy, ⌘ to move.")),
            ] + serverDragBindings + [
                HelpBinding(gesture: L10n.text("Hold a dragged item over a folder"), action: L10n.text("Opens it after the system spring-loading delay. Moving away or letting go cancels it.")),
                HelpBinding(gesture: L10n.text("Drop onto a name that exists"), action: L10n.text("A sheet asks whether to Replace, Keep Both, Skip or Stop. Replace sends the old item to the Trash, and Undo brings it back.")),
                HelpBinding(gesture: L10n.text("Drag a selected item"), action: L10n.text("Carry the whole selection. Dragging an item that is not selected moves only that item.")),
                HelpBinding(gesture: L10n.text("Double-click an archive"), action: L10n.text("Show what is inside in an archive window (or extract it, or open it in its app: Settings › Browsing › Archives).")),
                HelpBinding(gesture: L10n.text("In an archive window"), action: L10n.text("Double-click a folder to open it, a file to open a copy. Drag an item out to extract just that; drop files in to add them.")),
                HelpBinding(gesture: L10n.text("Double-click an image"), action: L10n.text("Open it as usual, or in Shark Photo Viewer when that is switched on in Settings › Browsing.")),
                HelpBinding(gesture: L10n.text("Right-click"), action: L10n.text("Item menu.")),
                HelpBinding(gesture: L10n.text("Right-click in the Trash"), action: TrashEmptier.usesFinder
                    ? L10n.text("Put Back for items Shark trashed (it knows where they came from), or Empty Trash, which asks Finder to do it. Other items offer Show in Finder.")
                    : L10n.text("Put Back for items Shark trashed (it knows where they came from), or Empty Trash. Other items offer Show in Finder.")),
                HelpBinding(gesture: L10n.text("Right-click a selection"), action: L10n.text("Act on the whole selection when the item is part of it; otherwise only on the item.")),
            ]
        ),
        HelpZone(
            title: L10n.text("Split panes"),
            summary: L10n.text("A tab split into several panes, each with its own header."),
            bindings: [
                HelpBinding(gesture: L10n.text("Click in a pane"), action: L10n.text("Make it the active pane, which glows. File actions and the toolbar follow it.")),
                HelpBinding(gesture: L10n.text("Drag the line between panes"), action: L10n.text("Resize them.")),
                HelpBinding(gesture: L10n.text("Click the buttons in a pane's header"), action: L10n.text("Split it right, split it down, or close it.")),
            ]
        ),
        HelpZone(
            title: L10n.text("The terminal drawer"),
            summary: L10n.text("The shell below the files."),
            bindings: [
                HelpBinding(gesture: L10n.text("Click"), action: L10n.text("Give the keyboard to the shell. Click a file to return the arrow keys to the file list.")),
                HelpBinding(gesture: L10n.text("Drag the top edge"), action: L10n.text("Resize the drawer.")),
            ]
        ),
        HelpZone(
            title: L10n.text("A tab"),
            summary: L10n.text("Pointing at a tab in the strip."),
            bindings: [
                HelpBinding(gesture: L10n.text("Click"), action: L10n.text("Switch to the tab.")),
                HelpBinding(gesture: L10n.text("Middle-click"), action: L10n.text("Close the tab.")),
                HelpBinding(gesture: L10n.text("Double-click"), action: L10n.text("Pin or unpin the tab.")),
                HelpBinding(gesture: L10n.text("Drag"), action: L10n.text("Reorder tabs. The others slide aside as you drag.")),
                HelpBinding(gesture: L10n.text("Hold a dragged item over a tab"), action: L10n.text("Switch to that tab after the system spring-loading delay.")),
                HelpBinding(gesture: L10n.text("Right-click"), action: L10n.text("Tab menu: Duplicate, Pin, Lock, Colour, Close Others, Reopen Closed Tab.")),
            ]
        ),
        HelpZone(
            title: L10n.text("The tab strip"),
            summary: L10n.text("Anywhere over the row of tabs."),
            bindings: [
                HelpBinding(gesture: L10n.text("Scroll the wheel"), action: L10n.text("Cycle through tabs. Down is the next tab, up is the previous one.")),
                HelpBinding(gesture: L10n.text("Right-click the + button"), action: L10n.text("Tab Groups.")),
            ]
        ),
        HelpZone(
            title: L10n.text("Sidebar and path bar"),
            summary: L10n.text("The sidebar (Places or Folder Tree) and the location capsule in the toolbar."),
            bindings: [
                HelpBinding(gesture: L10n.text("Click a folder in Folder Tree"), action: L10n.text("Open it. Click its arrow to expand or collapse without opening it.")),
                HelpBinding(gesture: L10n.text("Drag a folder into Favorites"), action: L10n.text("Add it as a shortcut. Drop between favorites to choose its place.")),
                HelpBinding(gesture: L10n.text("Drag a favorite"), action: L10n.text("Reorder it. Release it outside the sidebar to remove the shortcut; the folder stays.")),
                HelpBinding(gesture: L10n.text("Drop files onto a sidebar folder"), action: L10n.text("Move it there, or copy it if the folder is on another disk. Hold ⌥ to copy, ⌘ to move.")),
                HelpBinding(gesture: L10n.text("Drop files onto a path segment"), action: L10n.text("Move them into that folder. Holding the drag there opens it after the spring-loading delay.")),
                HelpBinding(gesture: L10n.text("Click Recents or Network"), action: L10n.text("Recents lists the last 100 files and folders you used, newest first: those you opened in Shark, plus what Spotlight saw you use (or, with Spotlight off, recent files in Desktop, Documents and Downloads). Network opens Connect to Server.")),
                HelpBinding(gesture: L10n.text("Click AirDrop, or drop files onto it"), action: L10n.text("Open the AirDrop page: send the files you had selected, drop files on it, or choose files. Files dropped on the row are sent right away. Right-click it to open the AirDrop window.")),
                HelpBinding(gesture: L10n.text("Click a tag"), action: L10n.text("Open a live Spotlight search for items with that tag.")),
                HelpBinding(gesture: L10n.text("Right-click a tag"), action: L10n.text("Rename it, change its color or delete it; files with it change too. Right-click the Tags heading for New Tag… and Manage Tags….")),
                HelpBinding(gesture: L10n.text("Click a Smart Folder"), action: L10n.text("Open its saved search and show live results.")),
                HelpBinding(gesture: L10n.text("Click the eject button beside a disk"), action: L10n.text("Eject it. macOS reports an error if it is busy.")),
                HelpBinding(gesture: L10n.text("Right-click an ejectable volume"), action: L10n.text("Eject the volume. Available in Places and Folder Tree; macOS reports an error if it is busy.")),
                HelpBinding(gesture: L10n.text("Right-click a place or folder"), action: L10n.text("Open in a new tab, show in Finder, add to Favorites, or refresh the tree.")),
                HelpBinding(gesture: L10n.text("Right-click a Smart Folder"), action: L10n.text("Rename it or remove it. Removing deletes only the saved search, never any files.")),
                HelpBinding(gesture: L10n.text("Middle-click a place or path segment"), action: L10n.text("Open it in a new tab. Recents, AirDrop and Network are not folders, so nothing happens there.")),
                HelpBinding(gesture: L10n.text("⌘-click a path segment"), action: L10n.text("Open it in a new tab.")),
                HelpBinding(gesture: L10n.text("Click the arrow beside a path segment"), action: L10n.text("Browse that folder's subfolders.")),
            ] + serverSidebarBindings
        ),
        HelpZone(
            title: L10n.text("Anywhere in the window"),
            summary: L10n.text("Works wherever the pointer is."),
            bindings: [
                HelpBinding(gesture: L10n.text("Click the copy progress in the status bar"), action: L10n.text("Open the list of running copies, where each one can be paused, resumed or cancelled.")),
                HelpBinding(gesture: L10n.text("Click the magnifier in the search field"), action: L10n.text("Search This Mac instead of this folder and its subfolders, and switch Name Only.")),
                HelpBinding(gesture: L10n.text("Click a recent server"), action: L10n.text("In Connect to Server, fill in that address. The x button forgets it.")),
                HelpBinding(gesture: L10n.text("Mouse side button (back)"), action: L10n.text("Go back in folder history.")),
                HelpBinding(gesture: L10n.text("Mouse side button (forward)"), action: L10n.text("Go forward in folder history.")),
                HelpBinding(gesture: L10n.text("⌃ + side button"), action: L10n.text("Previous or next tab.")),
                HelpBinding(gesture: L10n.text("⌘ + scroll wheel"), action: L10n.text("Make icons larger or smaller.")),
            ]
        ),
    ]
}

struct HelpView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.text("Explore Shark"))
                        .font(.title3.weight(.semibold))
                    Link(L10n.text("All Features"), destination: AppLinks.features)
                    Text(L10n.text("Browse the complete features list, including shortcuts and settings, on the Shark website."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.text("Shark and system dialogs"))
                        .font(.title3.weight(.semibold))
                    Text(L10n.text("Other apps use macOS Open and Save dialogs. Making Shark your default folder app does not replace those dialogs."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.text("Mouse"))
                        .font(.largeTitle.bold())
                    Text(L10n.text("What a click or scroll does depends on where the pointer is. Optional actions can be turned off in Settings › Browsing."))
                        .foregroundStyle(.secondary)
                }

                ForEach(MouseHelp.zones) { zone in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(zone.title).font(.title3.weight(.semibold))
                        Text(zone.summary).font(.callout).foregroundStyle(.secondary)
                        VStack(spacing: 0) {
                            ForEach(Array(zone.bindings.enumerated()), id: \.element.id) { index, binding in
                                HStack(alignment: .top, spacing: 16) {
                                    Text(binding.gesture)
                                        .font(.system(size: 12, weight: .semibold))
                                        .frame(width: 190, alignment: .leading)
                                    Text(binding.action)
                                        .font(.system(size: 12))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.vertical, 7)
                                .padding(.horizontal, 12)
                                if index < zone.bindings.count - 1 { Divider() }
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
                    }
                }

                Divider()
                    .padding(.top, 8)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(L10n.text("Feature request or bug?"))
                            .foregroundStyle(.secondary)
                        Link(L10n.text("Tell us"), destination: AppLinks.feedback)
                        Text("•")
                            .foregroundStyle(.secondary)
                        Link(L10n.text("Shark Website"), destination: AppLinks.website)
                        Text("•")
                            .foregroundStyle(.secondary)
                        Link(L10n.text("GitHub"), destination: AppLinks.repository)
                        Text("•")
                            .foregroundStyle(.secondary)
                        Link(L10n.text("Andrew Nasef"), destination: AppLinks.author)
                    }
                    .font(.callout)
                }
            }
            .padding(28)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .frame(minWidth: 560, minHeight: 420)
    }
}
