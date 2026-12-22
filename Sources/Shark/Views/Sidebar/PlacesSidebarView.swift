import SwiftUI
import AppKit
import Inject

/// What a sidebar row opens. Recents, AirDrop and Network are not folders: their url is only a placeholder.
private enum RowKind {
    case folder, recents, airdrop, network

    init(iconName: String) {
        switch iconName {
        case "airdrop": self = .airdrop
        case "network": self = .network
        default: self = .folder
        }
    }
}

public struct PlacesSidebarView: View {
    @ObserveInjection var inject
    @Bindable var navigationState: NavigationState
    @Environment(WorkspaceState.self) private var workspace: WorkspaceState?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var favoritesStore = SidebarFavoritesStore.shared
    @FocusState private var sidebarFocus: String?
    @State private var hoveredRow: String?
    /// The toolbar's top safe-area inset, added as plain padding because the scroll view ignores that
    /// safe area (GitHub #6). Starts at the unified toolbar height so the first frame does not jump;
    /// macOS 27 reports 0 in some layout passes, which would slide the rows under the window buttons (GitHub #8).
    @State private var topInset: CGFloat = 52
    @State private var dropTargetRow: String?
    @State private var locations: [SidebarItem] = Self.standardLocations
    @AppStorage(SidebarStyle.storageKey) private var sidebarStyleValue = SidebarStyle.places.rawValue
    @State private var folderTree = FolderTreeModel()
    /// Bumped when a place is shown or hidden in Settings, so the sidebar re-reads PlaceSetting.
    /// Which places are switched on. Any defaults write posts a change (window frames too,
    /// every frame of a sidebar animation), so the sidebar redraws only when this differs.
    @State private var placesRevision = PlaceSetting.allCases.map(\.isShown)

    private var isTree: Bool { SidebarStyle.preference(sidebarStyleValue) == .tree }

    private let fileSystemService = FileSystemService.shared

    public init(navigationState: NavigationState) {
        self.navigationState = navigationState
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Standalone top items (Recents, Shared), in both sidebar styles
                VStack(spacing: 0) {
                    if PlaceSetting.recents.isShown {
                        sidebarRow(
                            name: L10n.text("Recents"),
                            iconName: "clock",
                            url: FileManager.default.homeDirectoryForCurrentUser,
                            kind: .recents,
                            isTop: true
                        )
                    }
                    sidebarRow(
                        name: L10n.text("Shared"),
                        iconName: "folder.badge.person.crop",
                        url: URL(fileURLWithPath: "/Users/Shared"),
                        isTop: true
                    )
                }

                // Favorites section
                SidebarSectionGroup("Favorites", focus: $sidebarFocus, onDropFolders: { urls in
                    favoritesStore.insert(urls, at: favoritesStore.items.count)
                }) {
                    favoriteInsertion(at: fullIndex(of: visibleFavorites.first, after: false))
                    ForEach(visibleFavorites) { item in
                        sidebarRow(
                            name: item.name,
                            iconName: item.iconName,
                            url: item.url,
                            favorite: item
                        )
                        .favoriteDragSource(url: item.url) { favoritesStore.remove(item.id) }
                        favoriteInsertion(at: fullIndex(of: item, after: true))
                    }
                    Button { addFavorite() } label: {
                        Label(L10n.text("Add Favorite…"), systemImage: "plus")
                            .font(.system(size: 12))
                            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .focusable()
                    .focused($sidebarFocus, equals: "Favorites:add")
                    .onKeyPress(.space) { addFavorite(); return .handled }
                    .onKeyPress(.return) { addFavorite(); return .handled }
                    .modifier(SidebarRowFeedback(isFocused: sidebarFocus == "Favorites:add"))
                }

                // Tab Groups section
                if !TabGroupService.shared.groups.isEmpty {
                    SidebarSectionGroup("Tab Groups", focus: $sidebarFocus) {
                        ForEach(TabGroupService.shared.groups) { group in
                            Button(action: {
                                if let ws = workspace {
                                    TabGroupService.shared.restore(group: group, into: ws, replace: false)
                                }
                            }) {
                                HStack(spacing: 10) {
                                    Image(systemName: "square.grid.2x2")
                                        .font(.system(size: 17))
                                        .foregroundStyle(.primary)
                                        .frame(width: 22)
                                    Text(group.name)
                                        .font(.system(size: 14))
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(group.tabs.count)")
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                }
                                .frame(height: 32)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .focusable()
                            .focused($sidebarFocus, equals: "Tab Groups:" + group.id.uuidString)
                            .onKeyPress(.space) {
                                if let workspace { TabGroupService.shared.restore(group: group, into: workspace, replace: false) }
                                return .handled
                            }
                            .onKeyPress(.return) {
                                if let workspace { TabGroupService.shared.restore(group: group, into: workspace, replace: false) }
                                return .handled
                            }
                            .padding(.horizontal, 10)
                            .modifier(SidebarRowFeedback(isFocused: sidebarFocus == "Tab Groups:" + group.id.uuidString))
                            .contextMenu {
                                Button(L10n.text("Restore (Replace All)"), systemImage: "arrow.triangle.2.circlepath") {
                                    if let ws = workspace {
                                        TabGroupService.shared.restore(group: group, into: ws, replace: true)
                                    }
                                }
                                Button(L10n.text("Append Tabs"), systemImage: "plus.rectangle.on.rectangle") {
                                    if let ws = workspace {
                                        TabGroupService.shared.restore(group: group, into: ws, replace: false)
                                    }
                                }
                                Divider()
                                Button(L10n.text("Delete Group"), systemImage: "trash", role: .destructive) {
                                    TabGroupService.shared.deleteGroup(id: group.id)
                                }
                            }
                        }
                    }
                }



                if !SmartFolderStore.shared.items.isEmpty {
                    SidebarSectionGroup("Smart Folders", focus: $sidebarFocus) {
                        ForEach(SmartFolderStore.shared.items) { folder in smartFolderRow(folder) }
                    }
                }

                // Folder Tree replaces Locations
                if isTree {
                    SidebarSectionGroup("Folders", focus: $sidebarFocus) {
                        FolderTreeRows(roots: treeRoots, navigationState: navigationState, tree: folderTree,
                                       favoritesStore: favoritesStore, focus: $sidebarFocus,
                                       ejectableVolumes: Set(locations.filter(\.isEjectable).map(\.url)), onEject: ejectVolume)
                        // Not folders, so they sit under the tree instead of in it.
                        ForEach(treeExtraPlaces) { item in
                            sidebarRow(name: item.name, iconName: item.iconName, url: item.url, kind: RowKind(iconName: item.iconName))
                        }
                    }
                }

                if !isTree {
                // Locations section
                SidebarSectionGroup("Locations", focus: $sidebarFocus) {
                    ForEach(visibleLocations) { item in
                        sidebarRow(
                            name: item.name,
                            iconName: item.iconName,
                            url: item.url,
                            kind: RowKind(iconName: item.iconName),
                            isEjectable: item.isEjectable
                            )
                    }
                }
                }

                #if Sparkle
                ServersSidebarSection(navigationState: navigationState, workspace: workspace, focus: $sidebarFocus)
                #endif

                SidebarSectionGroup("Tags", focus: $sidebarFocus) {
                    ForEach(TagLibrary.shared.tags, id: \.name) { tag in tagRow(tag) }
                }
                // The header's menu; each tag row has its own.
                .contextMenu {
                    Button(L10n.text("New Tag…"), systemImage: "plus") { TagActions.newTag() }
                    Button(L10n.text("Manage Tags…"), systemImage: "tag") {
                        UserDefaults.standard.set(SettingsView.tagsTab, forKey: SettingsView.tabKey)
                        openSettings()
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 9 + topInset)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        // macOS 27 applied the scroll view's top inset when drawing but not when hit-testing, so clicks
        // and hover landed a row low (GitHub #6); as padding, both use one layout.
        .ignoresSafeArea(.container, edges: .top)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { if $0 > 0 { topInset = $0 } }
        .background {
            sidebarBackdrop
                .padding(.horizontal, 6)
                .padding(.bottom, 6)
                .padding(.top, 4)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
        .task {
            await loadSidebarItems()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)) { _ in
            Task { await loadSidebarItems() }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { _ in
            Task { await loadSidebarItems() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            let shown = PlaceSetting.allCases.map(\.isShown)
            if shown != placesRevision { placesRevision = shown }
        }
        .onKeyPress(.downArrow) { moveSidebarFocus(by: 1); return .handled }
        .onKeyPress(.upArrow) { moveSidebarFocus(by: -1); return .handled }
        .onChange(of: sidebarFocus) { _, focus in
            workspace?.sidebarHasKeyboardFocus = focus != nil
        }
        .onDisappear { workspace?.sidebarHasKeyboardFocus = false }
        .enableInjection()
    }

    @ViewBuilder
    private var sidebarBackdrop: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        if let theme = ThemeStore.shared.theme {
            shape.fill(theme.sidebarGradient)
                .overlay { shape.strokeBorder(theme.separatorColor, lineWidth: 0.75) }
        } else {
            systemSidebarBackdrop(shape)
        }
    }

    private func systemSidebarBackdrop(_ shape: RoundedRectangle) -> some View {
        shape
            .fill(reduceTransparency ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.ultraThinMaterial))
            .overlay {
                if colorScheme == .dark {
                    shape.fill(
                        LinearGradient(
                            colors: [Color(red: 0.05, green: 0.16, blue: 0.22).opacity(0.5), Color(red: 0.08, green: 0.11, blue: 0.11).opacity(0.65)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [ThemeStore.shared.accent.opacity(0.55), Color.primary.opacity(0.12), Color.primary.opacity(0.18)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
            }
    }

    @ViewBuilder
    private func sidebarRow(
        name: String,
        iconName: String,
        url: URL,
        favorite: SidebarFavorite? = nil,
        kind: RowKind = .folder,
        isTop: Bool = false,
        isEjectable: Bool = false
    ) -> some View {
        let section = favorite != nil ? "Favorites" : (isTop ? "Top" : "Locations")
        let rowID = "\(section):\(url.path)"
        let available = favorite?.isAvailable ?? true
        let isAncestor = favorite != nil && SidebarFavoritesStore.contains(url, currentFolder: navigationState.currentURL)
        let isRecents = kind == .recents
        // Their url is only a placeholder, so nothing opens, reveals or lands there.
        let isVirtualRow = kind != .folder
        // One row is highlighted: the virtual place showing (Recents, a tag, a Smart Folder), else the current folder.
        let isSelected = isRecents ? navigationState.showsRecents : kind == .airdrop ? navigationState.showsAirDrop : !isVirtualRow && navigationState.locationTitle == nil && navigationState.currentURL.standardizedFileURL.path == url.standardizedFileURL.path

        let activate = {
            sidebarFocus = rowID
            guard available else {
                if let favorite { locateFavorite(favorite) }
                return
            }
            // AirDrop is not a folder: it shows Shark's AirDrop page in place of the listing.
            if kind == .airdrop { navigationState.showAirDrop(); return }
            if kind == .recents { navigationState.showRecents(); return }
            // Network is not a folder either: it opens Connect to Server, where macOS does the browsing.
            if kind == .network { openWindow(id: "connect-server"); return }
            let isCmd = NSEvent.modifierFlags.contains(.command)
            if let workspace {
                workspace.open(url, from: navigationState, newTab: isCmd)
            } else {
                navigationState.navigateTo(url)
            }
        }

        Button(action: activate) {
            HStack(spacing: 10) {
                Group {
                    if name == "Applications" {
                        Path { path in
                            path.move(to: CGPoint(x: 8, y: 3))
                            path.addLine(to: CGPoint(x: 17, y: 19))
                            path.move(to: CGPoint(x: 13, y: 3))
                            path.addLine(to: CGPoint(x: 4, y: 19))
                            path.move(to: CGPoint(x: 3, y: 14))
                            path.addLine(to: CGPoint(x: 19, y: 14))
                        }
                        .stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 22, height: 22)
                    } else if kind == .airdrop {
                        AirDropGlyph()
                            .stroke(style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
                            .frame(width: 22, height: 22)
                    } else if name == "Desktop" {
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(lineWidth: 1.4)
                            .overlay(alignment: .top) {
                                Rectangle().frame(height: 1.4).padding(.top, 4)
                            }
                            .frame(width: 18, height: 14)
                            .frame(width: 22, height: 22)
                    } else {
                        Image(systemName: iconName)
                            .font(.system(size: 17, weight: .regular))
                            .frame(width: 22)
                    }
                }
                .foregroundStyle(.primary)
                .accessibilityHidden(true)

                Text(name)
                    .font(.system(size: 14, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer()
                if !available {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(L10n.text("Folder unavailable"))
                } else if isAncestor && !isSelected {
                    Circle().fill(ThemeStore.shared.accent.opacity(0.7)).frame(width: 5, height: 5)
                        .accessibilityLabel(L10n.text("Contains current folder"))
                }
                // Room for the eject button, which lies over the row's own button.
                if isEjectable { Color.clear.frame(width: 14, height: 1) }
            }
            .opacity(available ? 1 : 0.55)
            .frame(height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .trailing) {
            if isEjectable { SidebarEjectButton(name: name, url: url) { ejectVolume(url) } }
        }
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.primary.opacity(isSelected ? 0.09 : hoveredRow == rowID ? 0.045 : 0))
        )
        .overlay {
            if dropTargetRow == rowID {
                RoundedRectangle(cornerRadius: 6).strokeBorder(ThemeStore.shared.accent, lineWidth: 2)
                    .background(ThemeStore.shared.accent.opacity(0.08))
            }
            if sidebarFocus == rowID {
                RoundedRectangle(cornerRadius: 6).strokeBorder(ThemeStore.shared.accent, lineWidth: 1.5)
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($sidebarFocus, equals: rowID)
        .onKeyPress(.space) { activate(); return .handled }
        .onKeyPress(.return) { activate(); return .handled }
        // The row being left may report after the row being entered; only clear our own hover.
        .sidebarHover { hovering in
            if hovering { hoveredRow = rowID } else if hoveredRow == rowID { hoveredRow = nil }
        }
        .onKeyPress(.leftArrow) {
            guard section != "Top" else { return .ignored }
            sidebarFocus = "\(section):header"
            return .handled
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(available ? (isVirtualRow ? name : url.path) : L10n.text("Folder unavailable. Click to locate it."))
        .onMiddleClick {
            guard available, !isVirtualRow else { return }
            workspace?.open(url, from: navigationState, newTab: true)
        }
        .contextMenu {
            Button(L10n.text("Open in New Tab"), systemImage: "plus.rectangle.on.rectangle") {
                workspace?.open(url, from: navigationState, newTab: true)
            }
            .disabled(!available || isVirtualRow)
            Button(L10n.text("Show in Finder"), systemImage: "folder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                .disabled(!available || isVirtualRow)
            if kind == .airdrop {
                Button(L10n.text("Open AirDrop Window"), systemImage: "macwindow") { SystemFileActions.openAirDropWindow() }
            }
            if TrashLocation.isTrash(url) {
                Button(L10n.text("Empty Trash…"), systemImage: "trash.slash", role: .destructive) {
                    Task { await navigationState.emptyTrash() }
                }
            }
            if isEjectable {
                Divider()
                Button(L10n.format("Eject “%@”", L10n.literal(name)), systemImage: "eject") { ejectVolume(url) }
                    .disabled(VolumeEjectService.shared.ejecting.contains(url.standardizedFileURL))
            }
            if let favorite {
                Button(L10n.text("Locate Folder…"), systemImage: "folder.badge.questionmark") { locateFavorite(favorite) }
                Divider()
                Button(L10n.text("Remove from Favorites"), systemImage: "star.slash") { favoritesStore.remove(favorite.id) }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard available else { return false }
            if isVirtualRow {
                // Dropping on AirDrop shares the files; Recents and Network accept nothing.
                guard kind == .airdrop, SystemFileActions.canAirDrop(urls) else { return false }
                SystemFileActions.airDrop(urls)
                return true
            }
            return navigationState.acceptDrop(urls, into: url)
        } isTargeted: { targeted in
            dropTargetRow = targeted && (!isVirtualRow || kind == .airdrop) ? rowID : nil
            if available && !isVirtualRow {
                SpringLoader.shared.target(targeted, id: rowID) { navigationState.navigateTo(url) }
            }
        }
    }

    /// A saved search: opens its live results; rename and remove change only the definition.
    private func smartFolderRow(_ folder: SmartFolder) -> some View {
        let rowID = "Smart Folders:" + folder.id.uuidString
        let selected = navigationState.activeSmartFolderID == folder.id
        let activate = { sidebarFocus = rowID; navigationState.showSmartFolder(folder) }
        return Button(action: activate) {
            HStack(spacing: 10) {
                Image(systemName: "gearshape").font(.system(size: 17)).frame(width: 22)
                Text(folder.name).font(.system(size: 14)).lineLimit(1)
                Spacer()
            }
            .frame(height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($sidebarFocus, equals: rowID)
        .onKeyPress(.space) { activate(); return .handled }
        .onKeyPress(.return) { activate(); return .handled }
        .padding(.horizontal, 10)
        .background(selected ? ThemeStore.shared.accent.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .modifier(SidebarRowFeedback(isFocused: sidebarFocus == rowID))
        .contextMenu {
            Button(L10n.text("Rename…"), systemImage: "pencil") {
                if let name = SmartFolderStore.askName(title: L10n.text("Rename Smart Folder"), initial: folder.name) {
                    SmartFolderStore.shared.rename(folder.id, to: name)
                }
            }
            Button(L10n.text("Remove Smart Folder"), systemImage: "trash", role: .destructive) {
                SmartFolderStore.shared.remove(folder.id)
            }
        }
    }

    /// A tag in the sidebar opens a live Spotlight search for files with that tag; right-click edits it.
    private func tagRow(_ tag: FileTag) -> some View {
        let rowID = "Tags:" + tag.name
        let selected = navigationState.activeTag == tag
        let activate = { sidebarFocus = rowID; navigationState.showTag(tag) }
        return Button(action: activate) {
            HStack(spacing: 10) {
                Circle().fill(tag.swiftUIColor).frame(width: 12, height: 12).frame(width: 22)
                Text(tag.displayName).font(.system(size: 14)).lineLimit(1)
                Spacer()
            }
            .frame(height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($sidebarFocus, equals: rowID)
        .onKeyPress(.space) { activate(); return .handled }
        .onKeyPress(.return) { activate(); return .handled }
        .padding(.horizontal, 10)
        .background(selected ? ThemeStore.shared.accent.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .modifier(SidebarRowFeedback(isFocused: sidebarFocus == rowID))
        .accessibilityLabel(L10n.format("Files tagged %@", tag.displayName))
        .contextMenu { TagEditMenu(tag: tag) }
    }

    /// Favorites minus the default folders switched off in Settings.
    private var visibleFavorites: [SidebarFavorite] {
        _ = placesRevision
        return favoritesStore.items.filter { PlaceSetting.forFavorite($0.url)?.isShown ?? true }
    }

    private var visibleLocations: [SidebarItem] {
        _ = placesRevision
        return locations.filter {
            switch $0.iconName {
            case "icloud": PlaceSetting.iCloudDrive.isShown
            case "network": PlaceSetting.network.isShown
            default: true
            }
        }
    }

    private func moveSidebarFocus(by offset: Int) {
        var order = (PlaceSetting.recents.isShown ? ["Top:" + FileManager.default.homeDirectoryForCurrentUser.path] : []) + ["Top:/Users/Shared"]
        func expanded(_ section: String) -> Bool {
            UserDefaults.standard.object(forKey: "sidebar.section.\(section).expanded") as? Bool ?? true
        }
        order.append("Favorites:header")
        if expanded("Favorites") {
            order += visibleFavorites.map { "Favorites:" + $0.url.path }
            order.append("Favorites:add")
        }
        if !TabGroupService.shared.groups.isEmpty {
            order.append("Tab Groups:header")
            if expanded("Tab Groups") { order += TabGroupService.shared.groups.map { "Tab Groups:" + $0.id.uuidString } }
        }
        if !SmartFolderStore.shared.items.isEmpty {
            order.append("Smart Folders:header")
            if expanded("Smart Folders") { order += SmartFolderStore.shared.items.map { "Smart Folders:" + $0.id.uuidString } }
        }
        if isTree {
            order.append("Folders:header")
            if expanded("Folders") { order += folderTree.rows(for: treeRoots).map { "Tree:" + $0.id } }
            if expanded("Folders") { order += treeExtraPlaces.map { "Locations:" + $0.url.path } }
        } else {
            order.append("Locations:header")
            if expanded("Locations") { order += visibleLocations.map { "Locations:" + $0.url.path } }
        }
        #if Sparkle
        let servers = SavedServers.shared.servers
        if !servers.isEmpty {
            order.append("Servers:header")
            if expanded("Servers") { order += servers.map { ServerRowLabel.rowID($0) } }
        }
        #endif
        order.append("Tags:header")
        if expanded("Tags") { order += TagLibrary.shared.tags.map { "Tags:" + $0.name } }
        let current = sidebarFocus.flatMap { order.firstIndex(of: $0) } ?? (offset > 0 ? -1 : order.count)
        sidebarFocus = order[max(0, min(current + offset, order.count - 1))]
    }

    /// Home first, then iCloud, the startup disk, and mounted volumes (like Explorer's This PC).
    private var treeRoots: [FolderTreeRoot] {
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
        let places = visibleLocations.filter { !Self.isVirtualPlace($0) }
        let ordered = places.filter { $0.url.standardizedFileURL == home } + places.filter { $0.url.standardizedFileURL != home }
        return ordered.map { FolderTreeRoot(url: $0.url, name: $0.name, icon: $0.iconName) }
    }

    /// AirDrop and Trash are not folders in the tree. Matched by icon, since names are translated.
    private static func isVirtualPlace(_ item: SidebarItem) -> Bool { ["airdrop", "network", "trash"].contains(item.iconName) }

    private var treeExtraPlaces: [SidebarItem] {
        visibleLocations.filter { Self.isVirtualPlace($0) }
    }

    /// The position of `favorite` in the whole list, which also holds the favorites hidden in Settings.
    private func fullIndex(of favorite: SidebarFavorite?, after: Bool) -> Int {
        guard let favorite, let index = favoritesStore.items.firstIndex(where: { $0.id == favorite.id }) else {
            return after ? favoritesStore.items.count : 0
        }
        return after ? index + 1 : index
    }

    private func favoriteInsertion(at index: Int) -> some View {
        FavoriteInsertionTarget { urls in favoritesStore.insert(urls, at: index) }
    }

    private func addFavorite() {
        let panel = NSOpenPanel()
        panel.title = L10n.text("Add Folder to Favorites")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = L10n.text("Add")
        panel.begin { response in
            if response == .OK { _ = favoritesStore.insert(panel.urls, at: favoritesStore.items.count) }
        }
    }

    private func locateFavorite(_ favorite: SidebarFavorite) {
        let panel = NSOpenPanel()
        panel.title = L10n.format("Locate %@", L10n.literal(favorite.name))
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = L10n.text("Choose")
        panel.begin { response in
            if response == .OK, let url = panel.url { favoritesStore.relocate(favorite.id, to: url) }
        }
    }

    private static var standardLocations: [SidebarItem] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let iCloud = home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        // Like Finder, hide iCloud Drive when it is switched off (the folder does not exist).
        let iCloudItem = FileManager.default.fileExists(atPath: iCloud.path)
            ? [SidebarItem(name: "iCloud Drive", url: iCloud, iconName: "icloud", section: .places)] : []
        return iCloudItem + [
            SidebarItem(name: home.lastPathComponent, url: home, iconName: "house", section: .places),
            SidebarItem(name: "Macintosh HD", url: URL(fileURLWithPath: "/"), iconName: "internaldrive", section: .places),
            SidebarItem(name: L10n.text("Network"), url: URL(fileURLWithPath: "/Network"), iconName: "network", section: .places),
            SidebarItem(name: L10n.text("AirDrop"), url: URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"), iconName: "airdrop", section: .places),
            SidebarItem(name: L10n.text("Trash"), url: TrashLocation.userTrash, iconName: "trash", section: .places)
        ]
    }

    private func ejectVolume(_ url: URL) {
        Task {
            do {
                try await VolumeEjectService.shared.eject(url)
                await loadSidebarItems()
            } catch {
                navigationState.operationError = L10n.format("Could not eject “%@”: %@", L10n.literal(url.lastPathComponent), error.localizedDescription)
            }
        }
    }

    private func loadSidebarItems() async {
        // Render standard places immediately; volume discovery may wait on filesystem work.
        let mounted = await fileSystemService.mountedVolumes()
        guard !Task.isCancelled else { return }
        var updated = Self.standardLocations
        updated.insert(contentsOf: mounted.filter { $0.url.path != "/" }, at: updated.count - 1)
        locations = updated
    }

}
