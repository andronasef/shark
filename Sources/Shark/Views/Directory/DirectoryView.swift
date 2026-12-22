import SwiftUI
import AppKit
import UniformTypeIdentifiers
import SwiftTerm

public struct DirectoryView: View {
    @Bindable var navigationState: NavigationState
    @Environment(WorkspaceState.self) private var workspace: WorkspaceState?
    let pane: PaneIdentifier

    @State private var owningWindowNumber: Int?
    @State private var fseventsWatcher = FSEventsWatcher()
    @State private var showingNewItemSheet: NewItemType? = nil
    @State private var showingBatchRenameSheet: Bool = false
    @State private var contextRenameItems: [FileItem]?
    @State private var previewItem: FileItem? = nil
    @State private var folderIconTargets: URLSheetTargets?
    @State private var compressTargets: URLSheetTargets?
    @State private var filmstripClicks = DoubleClickTracker()

    private var shiftHeld: Bool { NSEvent.clickModifiers.contains(.shift) }
    private var canNavigateByKeyboard: Bool { !navigationState.isEditingPath && navigationState.renamingItemURL == nil }
    @State private var typeToSelectMonitor: Any? = nil
    @State private var diskSpaceSummary: String? = nil
    #if Sparkle
    /// True once the server has been connecting for 200 ms, so a warm master never flashes the Connecting state.
    @State private var connectingDelayElapsed = false
    #endif

    public init(
        navigationState: NavigationState,
        pane: PaneIdentifier = .primary
    ) {
        self.navigationState = navigationState
        self.pane = pane
    }

    public var body: some View {
        VStack(spacing: 0) {
            contentArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Accepts DroppedURL: files from anywhere and server items dragged inside Shark.
                .fileDropDestination { urls, _ in
                    navigationState.acceptDrop(urls, into: navigationState.currentURL)
                }
                .onCommandScrollZoom { delta in
                    navigationState.adjustZoom(delta: delta)
                }

            DirectoryStatusBar(navigationState: navigationState, diskSpaceSummary: diskSpaceSummary)
        }
        .themedContent()
        .onChange(of: navigationState.expandedFolders) { _, folders in fseventsWatcher.alsoWatch(folders) }
        .task(id: navigationState.currentURL) {
            let url = navigationState.currentURL
            await navigationState.reloadCurrentDirectory()
            guard !Task.isCancelled, navigationState.currentURL == url else { return }
            // A server folder has no FSEvents and no free-space figure; it is re-read on reload instead.
            guard url.isFileURL else {
                fseventsWatcher.stop()
                diskSpaceSummary = nil
                return
            }
            setupFSEventsWatcher()
            // Volume capacity can block on network volumes, so it is read once per folder, off main.
            let summary = await Task.detached { DiskSpaceService.shared.getDiskSpace(for: url)?.summary }.value
            guard !Task.isCancelled, navigationState.currentURL == url else { return }
            diskSpaceSummary = summary
        }
        #if Sparkle
        .task(id: remoteIsConnecting) {
            connectingDelayElapsed = false
            guard remoteIsConnecting else { return }
            try? await Task.sleep(for: .milliseconds(200))
            if !Task.isCancelled { connectingDelayElapsed = true }
        }
        #endif
        .alert(
            "The operation couldn’t be completed",
            isPresented: Binding(
                get: { navigationState.operationError != nil },
                set: { if !$0 { navigationState.operationError = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(navigationState.operationError ?? "")
        }
        .alert(item: Binding(get: { navigationState.archiveFallback }, set: { navigationState.archiveFallback = $0 })) { fallback in
            Alert(
                title: Text(L10n.text("The archive couldn’t be extracted")),
                message: Text(fallback.message),
                primaryButton: .default(Text(L10n.text("Open with Archive Utility"))) { OpenWithService.openWithArchiveUtility(fallback.archive) },
                secondaryButton: .cancel()
            )
        }
        .sheet(item: Binding(
            get: { navigationState.pendingCollision },
            set: { if $0 == nil { navigationState.answerCollision(.stop) } }
        )) { prompt in
            CollisionSheet(prompt: prompt) { choice, all in navigationState.answerCollision(choice, applyToAll: all) }
        }
        .background(WindowNumberReader { owningWindowNumber = $0 })
        .onAppear {
            if typeToSelectMonitor == nil {
                typeToSelectMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    guard event.windowNumber == owningWindowNumber else { return event }
                    if workspace?.sidebarHasKeyboardFocus == true { return event }
                    if let ws = workspace, ws.activeNavigationState !== navigationState {
                        return event
                    }
                    guard let window = event.window,
                          !(window.firstResponder is NSTextView),
                          !(window.firstResponder is NSTextField),
                          !(window.firstResponder is SwiftTerm.TerminalView) else {
                        return event
                    }
                    guard !navigationState.isEditingPath && navigationState.renamingItemURL == nil else {
                        return event
                    }
                    if let ws = workspace, ws.isCommandPalettePresented {
                        return event
                    }

                    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                    // List opens and closes folders in place with Right and Left. Its outline view takes
                    // those keys before any SwiftUI shortcut, so they are caught here.
                    if navigationState.viewMode == .details, event.keyCode == 123 || event.keyCode == 124,
                       flags.subtracting([.numericPad, .function]).isEmpty {
                        Task { await navigationState.treeArrow(right: event.keyCode == 124) }
                        return nil
                    }
                    if flags.isEmpty || flags == .shift {
                        if let chars = event.characters, let firstChar = chars.first, !firstChar.isWhitespace && !firstChar.isNewline {
                            TypeToSelectCoordinator.shared.appendCharacter(firstChar, in: navigationState)
                            return nil
                        }
                    }
                    return event
                }
            }
        }
        .onDisappear {
            fseventsWatcher.stop()
            if let monitor = typeToSelectMonitor {
                NSEvent.removeMonitor(monitor)
                typeToSelectMonitor = nil
            }
        }
        .popover(item: $previewItem, arrowEdge: .trailing) { item in
            HoverPreviewCard(item: item)
                .padding(4)
        }
        .sheet(item: $compressTargets) { targets in
            CompressSheet(urls: targets.urls) { options in Task { await navigationState.compress(targets.urls, options: options) } }
        }
        .sheet(item: $folderIconTargets) { targets in
            FolderIconSheet(targets: targets) { Task { await navigationState.reloadCurrentDirectory() } }
        }
        .sheet(item: $showingNewItemSheet) { itemType in
            NewItemSheet(
                type: itemType,
                parentURL: navigationState.currentURL,
                navigationState: navigationState,
                onCreated: {
                    Task { await navigationState.reloadCurrentDirectory() }
                }
            )
        }
        .sheet(isPresented: $showingBatchRenameSheet, onDismiss: { contextRenameItems = nil }) {
            let selectedItems = contextRenameItems ?? navigationState.selectedItems
            BatchRenameSheet(
                items: selectedItems,
                onRenameComplete: {
                    Task { await navigationState.refreshAfterMutation() }
                }
            )
        }
        .contextMenu {
            // Deferred like the item menu: the closure runs when the view is built, and this menu reads the
            // selection, file types and the Option key.
            DeferredMenu { directoryBackgroundContextMenu }
        }
        .background {
            // Only the active pane registers shortcuts. An inactive pane must
            // not win SwiftUI's duplicate-key-equivalent lookup.
            // The command palette owns the keyboard while open, including the arrow keys.
            // A rename or path editor owns the keyboard too: these shortcuts are key equivalents and would
            // take the arrows, Return and Home/End before the text editor sees them.
            if navigationState.renamingItemURL == nil && !navigationState.isEditingPath && workspace?.isCommandPalettePresented != true && !TerminalKeyboardOwnership.shared.isFocused(in: NSApp.keyWindow) && workspace?.sidebarHasKeyboardFocus != true && (workspace == nil || workspace?.activeNavigationState === navigationState) {
                // Local fallback keyboard shortcuts for instant responsiveness. Titles are `String()`, not "":
                // a "" literal is a localized key, and SwiftUI re-reads the strings file for it on every update.
                Group {
                    Button(String()) { navigationState.zoomIn() }
                        .defaultAlias(of: .zoomIn, "+", modifiers: .command)
                    Button(String()) { navigationState.zoomIn() }
                        .keyboardShortcut("=", modifiers: .command)
                    Button(String()) { navigationState.zoomOut() }
                        .defaultAlias(of: .zoomOut, "-", modifiers: .command)
                    Button(String()) { navigationState.resetZoom() }
                        .defaultAlias(of: .actualSize, "0", modifiers: .command)

                    // Windows Explorer Alt Navigation Shortcuts
                    Button(String()) { navigationState.goBack() }
                        .defaultAlias(of: .back, .leftArrow, modifiers: .option)
                    Button(String()) { navigationState.goForward() }
                        .defaultAlias(of: .forward, .rightArrow, modifiers: .option)
                    Button(String()) { navigationState.goUp() }
                        .keyboardShortcut(.upArrow, modifiers: .option)
                    Button(String()) { navigationState.isEditingPath = true }
                        .keyboardShortcut("d", modifiers: .option)

                    // Arrow / Home / End item navigation (Windows Explorer & Finder).
                    // SwiftUI resolves a Shift+Arrow to the plain-arrow shortcut, so one set of bindings reads
                    // the Shift state itself: Shift extends the selection, no Shift moves it.
                    // Up / Down move row by row in Grid and one item at a time in List.
                    Button(String()) {
                        guard canNavigateByKeyboard else { return }
                        navigationState.selectAboveItem(approximateColumns: [.grid, .mosaic].contains(navigationState.viewMode) ? nil : 1, extendingSelection: shiftHeld)
                    }
                    .keyboardShortcut(.upArrow, modifiers: [])

                    Button(String()) {
                        guard canNavigateByKeyboard else { return }
                        navigationState.selectBelowItem(approximateColumns: [.grid, .mosaic].contains(navigationState.viewMode) ? nil : 1, extendingSelection: shiftHeld)
                    }
                    .keyboardShortcut(.downArrow, modifiers: [])

                    Button(String()) {
                        guard canNavigateByKeyboard else { return }
                        navigationState.selectPreviousItem(extendingSelection: shiftHeld)
                    }
                    .keyboardShortcut(.leftArrow, modifiers: [])

                    Button(String()) {
                        guard canNavigateByKeyboard else { return }
                        navigationState.selectNextItem(extendingSelection: shiftHeld)
                    }
                    .keyboardShortcut(.rightArrow, modifiers: [])

                    Button(String()) {
                        guard canNavigateByKeyboard else { return }
                        navigationState.selectFirstItem(extendingSelection: shiftHeld)
                    }
                    .keyboardShortcut(.home, modifiers: [])

                    Button(String()) {
                        guard canNavigateByKeyboard else { return }
                        navigationState.selectLastItem(extendingSelection: shiftHeld)
                    }
                    .keyboardShortcut(.end, modifiers: [])

                    // Return starts inline rename (Finder standard, CMD-03)
                    Button(String()) {
                        guard !navigationState.isEditingPath && navigationState.renamingItemURL == nil else { return }
                        if let firstSelected = navigationState.selectedItems.first {
                            navigationState.startRenaming(url: firstSelected.url)
                        }
                    }
                    .keyboardShortcut(.return, modifiers: [])

                    // F2 starts inline rename (Windows Explorer standard, CMD-03)
                    Button(String()) {
                        guard !navigationState.isEditingPath && navigationState.renamingItemURL == nil else { return }
                        if let firstSelected = navigationState.selectedItems.first {
                            navigationState.startRenaming(url: firstSelected.url)
                        }
                    }
                    .defaultAlias(of: .rename, .f(2), modifiers: [])

                    // Cmd+Down to open selected item (Finder standard, CMD-03)
                    Button(String()) {
                        guard !navigationState.isEditingPath && navigationState.renamingItemURL == nil else { return }
                        if let firstSelected = navigationState.selectedItems.first {
                            handleActivate(firstSelected)
                        }
                    }
                    .keyboardShortcut(.downArrow, modifiers: .command)

                    // Cmd+O to open selected item
                    Button(String()) {
                        guard !navigationState.isEditingPath && navigationState.renamingItemURL == nil else { return }
                        if let firstSelected = navigationState.selectedItems.first {
                            handleActivate(firstSelected)
                        }
                    }
                    .defaultAlias(of: .openSelected, "o", modifiers: .command)

                    // Cmd+Up to navigate to enclosing folder (Finder standard, CMD-03)
                    Button(String()) {
                        guard !navigationState.isEditingPath && navigationState.renamingItemURL == nil else { return }
                        navigationState.goUp()
                    }
                    .defaultAlias(of: .enclosingFolder, .upArrow, modifiers: .command)
                }
                .opacity(0)
                .allowsHitTesting(false)
            }
        }
        .simultaneousGesture(TapGesture().onEnded {
            if TerminalKeyboardOwnership.ownsFirstResponder(in: NSApp.keyWindow) {
                NSApp.keyWindow?.makeFirstResponder(NSApp.keyWindow?.contentView)
            }
        })
        .enableInjection()
    }

    private func setupFSEventsWatcher() {
        fseventsWatcher.watch(url: navigationState.currentURL) { [weak navigationState] in
            Task { @MainActor in
                navigationState?.requestReload()
            }
        }
        fseventsWatcher.alsoWatch(navigationState.expandedFolders)
    }

    // MARK: - Main Content Area
    @ViewBuilder
    private var contentArea: some View {
        #if Sparkle
        if let presentation = remotePresentation {
            RemoteConnectionStateView(presentation: presentation) { action in
                switch action {
                case .reconnect, .tryAgain: navigationState.reconnect()
                case .goBack: navigationState.canGoBack ? navigationState.goBack() : navigationState.goUp()
                case .goUp: navigationState.goUp()
                case .cancel: navigationState.cancelConnecting()
                case .copyCommand, .showDetails: break // the state view handles these itself
                }
            }
            .id(presentation.title)
        } else {
            listingArea
        }
        #else
        listingArea
        #endif
    }

    #if Sparkle
    private var remoteServer: SFTPServer? { SFTPLocation(url: navigationState.currentURL)?.server }

    private var remoteIsConnecting: Bool {
        guard let server = remoteServer else { return false }
        return SFTPConnections.shared.state(for: server) == .connecting
    }

    /// The state that replaces a remote pane's listing, if any. A pane that already has a listing keeps it
    /// while the server reconnects (the status bar says so), so Connecting only shows over an empty pane.
    private var remotePresentation: RemoteStatePresentation? {
        guard let server = remoteServer else { return nil }
        let name = server.displayName
        if let failure = navigationState.remoteFailure { return RemoteStatePresentation(failure: failure, serverName: name) }
        if navigationState.remoteDisconnected { return .disconnected(serverName: name) }
        if connectingDelayElapsed, remoteIsConnecting, navigationState.items.isEmpty { return .connecting(serverName: name) }
        return nil
    }
    #endif

    @ViewBuilder
    private var listingArea: some View {
        // Recents, tags and searches list results, not the folder they came from: its load state and
        // errors are not theirs to show.
        let showsResults = navigationState.isShowingSearchResults
        if navigationState.showsAirDrop {
            AirDropPane(navigationState: navigationState)
        } else if !showsResults && navigationState.isLoading && navigationState.items.isEmpty {
            VStack(spacing: 12) {
                ProgressView()
                Text(navigationState.isTrashFolder ? L10n.text("Loading Trash…")
                     : navigationState.isRemote ? L10n.text("Loading folder contents…") : L10n.text("Loading directory..."))
                    .foregroundStyle(.secondary)
                    .font(.callout)
                if navigationState.isTrashFolder {
                    Text(L10n.text("A large Trash can take a few seconds the first time."))
                        .foregroundStyle(.tertiary)
                        .font(.caption)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !showsResults && navigationState.errorMessage != nil && navigationState.isPermissionError && navigationState.isTrashFolder {
            trashAccessView
        } else if !showsResults, let error = navigationState.errorMessage {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 36))
                    .foregroundColor(.orange)
                Text("Unable to open directory")
                    .font(.headline)
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                if navigationState.isPermissionError {
                    Text("Shark requires authorization to browse this folder.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    HStack(spacing: 8) {
                        Button("Grant Access...") {
                            Task { await navigationState.requestFolderAccess() }
                        }
                        .buttonStyle(.borderedProminent)

                        Button("Privacy Settings") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                        }
                    }
                }
                if navigationState.isPermissionError {
                    Button("Try Again") {
                        Task { await navigationState.reloadCurrentDirectory() }
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button("Try Again") {
                        Task { await navigationState.reloadCurrentDirectory() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if showsResults && navigationState.filteredAndSortedItems.isEmpty {
            VStack(spacing: 12) {
                if navigationState.isSearching {
                    ProgressView()
                    Text(L10n.text("Searching…")).foregroundStyle(.secondary).font(.callout)
                } else {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 44, weight: .light))
                        .foregroundColor(.secondary.opacity(0.6))
                    Text(L10n.text("No Matching Items")).font(.system(size: 15, weight: .semibold))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if navigationState.filteredAndSortedItems.isEmpty {
            DirectoryEmptyStateView(
                isFilterActive: !navigationState.filterText.isEmpty,
                isRemote: navigationState.isRemote,
                onClearFilter: { navigationState.filterText = "" },
                onNewFolder: { showingNewItemSheet = .folder }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .background(Color.clear)
            .contextMenu {
                directoryBackgroundContextMenu
            }
        } else {
            switch navigationState.viewMode {
            case .details:
                DetailsTableView(
                    navigationState: navigationState,
                    onActivate: handleActivate,
                    contextMenu: contextMenu
                )
            case .grid:
                IconsGridView(
                    navigationState: navigationState,
                    onActivate: handleActivate,
                    contextMenu: contextMenu
                )
            case .compact:
                MillerColumnsView(
                    navigationState: navigationState,
                    onActivate: handleActivate,
                    contextMenu: contextMenu
                )
            case .gallery:
                galleryView
            case .mosaic:
                MosaicView(
                    navigationState: navigationState,
                    onActivate: handleActivate,
                    contextMenu: contextMenu
                )
            case .diskUsage:
                DiskUsageView(
                    navigationState: navigationState,
                    onActivate: handleActivate,
                    contextMenu: contextMenu
                )
            }
        }
    }

    // MARK: - Gallery View
    private var galleryView: some View {
        VStack(spacing: 0) {
            let selectedItem = navigationState.filteredAndSortedItems.first { navigationState.selectedItemIDs.contains($0.id) }
                ?? navigationState.filteredAndSortedItems.first

            // Hero Preview Area
            if let item = selectedItem {
                VStack(spacing: 12) {
                    Spacer()
                    FileThumbnailView(item: item, size: 320)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .shadow(color: .black.opacity(0.2), radius: 6, y: 3)

                    Text(item.name)
                        .font(.headline)
                        .lineLimit(1)
                    if !item.isRemote { TagDots(tags: item.tags) }

                    Text("\(item.kindDescription) • \(item.formattedSize)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if item.isRemote && !item.isDirectory {
                        Text(L10n.text("Press Space to preview"))
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor).opacity(0.4))
            }

            Divider()

            // Horizontal Filmstrip
            ScrollView(.horizontal, showsIndicators: true) {
                LazyHStack(spacing: 12) {
                    ForEach(navigationState.filteredAndSortedItems) { item in
                      SelectionReader(flag: navigationState.selectionFlag(for: item.id)) { isSelected in
                        VStack(spacing: 4) {
                            FileThumbnailView(item: item, size: 48)
                                .frame(width: 48, height: 48)

                            Text(item.name)
                                .font(.system(size: 10, weight: isSelected ? .medium : .regular))
                                .foregroundStyle(isSelected ? AnyShapeStyle(ThemeStore.shared.selectedText) : AnyShapeStyle(.primary))
                                .lineLimit(1)
                                .frame(width: 60)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .overlay(alignment: .bottom) { TagDots(tags: item.tags).offset(y: 7) }
                                .background(
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(isSelected ? ThemeStore.shared.selection : Color.clear)
                                )
                        }
                        .contentShape(Rectangle())
                        .opacity(navigationState.isCut(item) ? 0.45 : 1.0)
                        // One tap handler: a separate double-tap gesture held every single click back.
                        .onTapGesture {
                            if filmstripClicks.isDoubleClick(on: item.url) { handleActivate(item); return }
                            navigationState.click(
                                item,
                                command: NSEvent.clickModifiers.contains(.command),
                                shift: NSEvent.clickModifiers.contains(.shift)
                            )
                        }
                        .fileItemAccessibility(item, isSelected: isSelected) { handleActivate(item) }
                        .fileDragSource(item: item, navigationState: navigationState)
                        .onRightClickSelect {
                            if !navigationState.selectedItemIDs.contains(item.url) {
                                navigationState.selectedItemIDs = [item.url]
                            }
                        }
                        .fileDropDestination { urls, _ in
                            guard item.isNavigableDirectory else { return false }
                            return navigationState.acceptDrop(urls, into: item.url)
                        } isTargeted: { targeted in
                            guard item.isNavigableDirectory else { return }
                            SpringLoader.shared.target(targeted, id: item.url) { navigationState.navigateTo(item.url) }
                        }
                        .onMiddleClick {
                            if item.isNavigableDirectory {
                                workspace?.open(item.url, from: navigationState, newTab: true)
                            }
                        }
                        .contextMenu {
                            DeferredMenu { contextMenu(for: item) }
                        }
                        .fileHoverPreview(item, isRenaming: navigationState.renamingItemURL == item.url)
                      }
                    }
                }
                .padding(10)
            }
            .frame(height: 90)
        }
    }


    // MARK: - Actions
    private func handleActivate(_ item: FileItem) {
        if item.cloudState == .cloudOnly && !item.isNavigableDirectory {
            Task {
                guard await navigationState.ensureDownloaded(item.url) else { return }
                openActivated(item)
                await navigationState.reloadCurrentDirectory()
            }
        } else {
            openActivated(item)
        }
    }

    private func openActivated(_ item: FileItem) {
        #if Sparkle
        // A link on a server is only known to be a folder once the server says so.
        if item.isRemote, item.isSymlink, !item.isNavigableDirectory {
            let isCmd = NSEvent.modifierFlags.contains(.command)
            Task {
                let opened = await navigationState.openRemoteSymlink(item) { folder in
                    if let workspace { workspace.open(folder, from: navigationState, newTab: isCmd) } else { navigationState.navigateTo(folder) }
                }
                if !opened, navigationState.remoteFailure == nil { openRemoteFile(item) }
            }
            return
        }
        // A file on a server is fetched, opened in its own app and uploaded again on every save. No Shark Photo Viewer
        // and no Recents: neither works on a copy that is not on this Mac (UI-SPEC sections 7 and 8).
        if item.isRemote, !item.isNavigableDirectory {
            openRemoteFile(item)
            return
        }
        #endif
        if let folder = item.isNavigableDirectory ? item.url : item.aliasedFolder {
            let isCmd = NSEvent.modifierFlags.contains(.command)
            if let workspace {
                workspace.open(folder, from: navigationState, newTab: isCmd)
            } else {
                navigationState.navigateTo(folder)
            }
        } else {
            openFile(item)
        }
    }

    #if Sparkle
    /// Add to Sidebar: saves a server folder as a Servers row.
    private func addServerFolderToSidebar(_ url: URL) {
        guard let location = SFTPLocation(url: url) else { return }
        SavedServers.shared.remember(location.server, path: location.path)
    }

    private func openRemoteFile(_ item: FileItem) {
        guard let location = SFTPLocation(url: item.url) else { return }
        Task {
            do { try await RemoteEditCache.shared.open(location) } catch {
                navigationState.operationError = RemoteFailure.transferReason(error)
            }
        }
    }
    #endif

    private func openFile(_ item: FileItem) {
        if ArchiveBrowser.canBrowse(item.url) {
            switch SharkSettings.shared.archiveOpenAction {
            case .window:
                RecentItems.record(item.url)
                ArchiveWindowController.show(item.url)
                return
            case .extractHere:
                Task { await navigationState.extract([item.url]) }
                return
            case .systemApp: break
            }
        }
        if UserDefaults.standard.bool(forKey: "openImagesInShark"), PhotoViewerWindowController.supports(url: item.url) {
            RecentItems.record(item.url)
            PhotoViewerWindowController.open(items: navigationState.filteredAndSortedItems, initialURL: item.url)
        } else {
            RecentItems.record(item.url)
            NSWorkspace.shared.open(item.url)
        }
    }

    /// A server item gets only what works there; the rest is left out rather than disabled (UI-SPEC section 8).
    @ViewBuilder
    private func contextMenu(for item: FileItem) -> some View {
        if navigationState.isRemote { remoteContextMenu(for: item) } else { localContextMenu(for: item) }
    }

    @ViewBuilder
    private func remoteContextMenu(for item: FileItem) -> some View {
        let targets = navigationState.contextItems(for: item)
        let urls = targets.map(\.url)
        let isMultiple = targets.count > 1
        Button(isMultiple ? L10n.format("Open %d Items", targets.count) : L10n.text("Open"), systemImage: "arrow.up.forward.app") {
            openContextItems(targets)
        }
        if !isMultiple && item.isNavigableDirectory {
            Button(L10n.text("Open in New Tab"), systemImage: "plus.rectangle.on.rectangle") { workspace?.newTab(url: item.url) }
            #if Sparkle
            Button(L10n.text("Add to Sidebar"), systemImage: "sidebar.left") { addServerFolderToSidebar(item.url) }
            #endif
        }
        Button(L10n.text("Quick Look"), systemImage: "eye") { QuickLookCoordinator.shared.toggleQuickLook(for: urls) }
        Divider()
        TerminalMenuItems(url: isMultiple ? navigationState.currentURL : item.url, workspace: workspace, source: navigationState,
                          isFolder: isMultiple || item.isDirectory)
        Divider()
        Button(L10n.text("Cut"), systemImage: "scissors") { FileClipboardService.shared.cut(urls) }
        Button(L10n.text("Copy"), systemImage: "doc.on.doc") { FileClipboardService.shared.copy(urls) }
        if !isMultiple && item.isNavigableDirectory && FileClipboardService.shared.hasItemsToPaste {
            Button(L10n.text("Paste into Folder"), systemImage: "doc.on.clipboard") {
                Task { await navigationState.paste(into: item.url) }
            }
        }
        if !isMultiple {
            Divider()
            Button(L10n.text("Rename"), systemImage: "pencil") { navigationState.startRenaming(url: item.url) }
        }
        // A server path, not the sftp address: `url.path` is the path on the server.
        Menu(L10n.text("Copy Path"), systemImage: "link") {
            Button(L10n.text("Full Path")) { copyContextText(urls.map(\.path).joined(separator: "\n")) }
            Button(L10n.text("Relative Path")) { copyContextText(targets.map(\.name).joined(separator: "\n")) }
            Button(L10n.text("POSIX Quoted Path")) { copyContextText(urls.map { $0.path.shellQuoted }.joined(separator: " ")) }
        }
        Divider()
        deletePermanentlyButton(targets)
    }

    /// A server has no Trash: Delete Permanently… replaces Move to Trash and asks first (UI-SPEC section 8).
    private func deletePermanentlyButton(_ targets: [FileItem]) -> some View {
        Button(targets.count > 1 ? L10n.format("Delete %d Items Permanently…", targets.count) : L10n.text("Delete Permanently…"),
               systemImage: "xmark.bin", role: .destructive) {
            // The menu may have been opened on an item outside the selection.
            navigationState.selectedItemIDs = Set(targets.map(\.id))
            Task { await navigationState.deleteSelectedPermanently() }
        }
    }

    @ViewBuilder
    private func localContextMenu(for item: FileItem) -> some View {
        let targets = navigationState.contextItems(for: item)
        let urls = targets.map(\.url)
        let isMultiple = targets.count > 1
        Button(isMultiple ? L10n.format("Open %d Items", targets.count) : L10n.text("Open"), systemImage: "arrow.up.forward.app") {
            openContextItems(targets)
        }
        if OpenWithService.canOpenWith(targets) {
            Menu(L10n.text("Open With"), systemImage: "arrow.up.forward.square") {
                let apps = OpenWithService.applications(for: targets)
                if apps.isEmpty {
                    Text(isMultiple ? L10n.text("No app opens all of these files") : L10n.text("No compatible apps"))
                }
                ForEach(apps, id: \.self) { app in
                    Button {
                        OpenWithService.open(urls, with: app) { navigationState.operationError = $0 }
                    } label: {
                        Label {
                            Text(app.deletingPathExtension().lastPathComponent)
                        } icon: {
                            Image(nsImage: OpenWithService.menuIcon(for: app))
                                .renderingMode(.original)
                        }
                    }
                }
                Divider()
                Button(L10n.text("Other…"), systemImage: "ellipsis.circle") {
                    OpenWithService.chooseApplication(for: urls) { navigationState.operationError = $0 }
                }
            }
        }
        if !item.isDirectory {
            if targets.allSatisfy({ PhotoViewerWindowController.supports(url: $0.url) }) {
                Button(L10n.text("Open in Shark Photo Viewer"), systemImage: "photo.on.rectangle") {
                    PhotoViewerWindowController.open(items: navigationState.filteredAndSortedItems, initialURL: item.url)
                }
                if isMultiple {
                    Button(L10n.text("View Selected Photos"), systemImage: "photo.stack") {
                        PhotoViewerWindowController.open(items: targets, initialURL: item.url, selectedURLs: Set(urls))
                    }
                }
            }
            if !isMultiple { Button(L10n.text("Shark Preview"), systemImage: "macwindow") { previewItem = item } }
        }
        if !isMultiple && item.isNavigableDirectory {
            Button(L10n.text("Open in New Tab"), systemImage: "plus.rectangle.on.rectangle") { workspace?.newTab(url: item.url) }
            Button(L10n.text("Browse Subfolders…"), systemImage: "list.bullet.indent") {
                let builder = SubfolderMenuBuilder { url, inNewTab in
                    if inNewTab { workspace?.open(url, from: navigationState, newTab: true) }
                    else { navigationState.navigateTo(url) }
                }
                if let event = NSApp.currentEvent, let view = NSApp.keyWindow?.contentView {
                    NSMenu.popUpContextMenu(builder.buildMenu(for: item.url), with: event, for: view)
                }
            }
        }
        if !isMultiple && item.isPackage && item.isDirectory {
            Button(L10n.text("Show Package Contents"), systemImage: "shippingbox") {
                workspace?.open(item.url, from: navigationState, newTab: NSEvent.modifierFlags.contains(.command))
            }
        }
        Button(L10n.text("Quick Look"), systemImage: "eye") { QuickLookCoordinator.shared.toggleQuickLook(for: urls) }
        Button(L10n.text("Share…"), systemImage: "square.and.arrow.up") { OpenWithService.share(urls) }
        Button(L10n.text("Show in Finder"), systemImage: "folder") { NSWorkspace.shared.activateFileViewerSelecting(urls) }
        if navigationState.isTrashFolder { trashMenuItems(urls) }
        cloudMenuItems(targets)
        tagMenuItems(targets)
        Divider()
        TerminalMenuItems(url: isMultiple ? navigationState.currentURL : item.url, workspace: workspace, source: navigationState,
                          isFolder: isMultiple || item.isDirectory)
        Divider()
        Button(L10n.text("Cut"), systemImage: "scissors") { FileClipboardService.shared.cut(urls) }
        Button(L10n.text("Copy"), systemImage: "doc.on.doc") { FileClipboardService.shared.copy(urls) }
        if !isMultiple && item.isNavigableDirectory && FileClipboardService.shared.hasItemsToPaste {
            Button(L10n.text("Paste into Folder"), systemImage: "doc.on.clipboard") {
                Task { await navigationState.paste(into: item.url) }
            }
        }
        Divider()
        Button(isMultiple ? L10n.text("Batch Rename…") : L10n.text("Rename"), systemImage: "pencil") {
            if isMultiple { contextRenameItems = targets; showingBatchRenameSheet = true }
            else { navigationState.startRenaming(url: item.url) }
        }
        fileActionItems(urls)
        Menu(L10n.text("Copy Path"), systemImage: "link") {
            Button(L10n.text("Full Path")) { copyContextText(urls.map(\.path).joined(separator: "\n")) }
            Button(L10n.text("Relative Path")) { copyContextText(targets.map(\.name).joined(separator: "\n")) }
            Button(L10n.text("POSIX Quoted Path")) { copyContextText(urls.map { $0.path.shellQuoted }.joined(separator: " ")) }
        }
        if !isMultiple && item.isDirectory {
            Button(L10n.text("Calculate Size"), systemImage: "chart.pie") { FolderSizeWindowController.show(urls: [item.url]) }
        }
        if targets.allSatisfy({ $0.isDirectory && !$0.isPackage && !$0.isRemote }) {
            Button(L10n.text("Customize Icon…"), systemImage: "paintpalette") { folderIconTargets = URLSheetTargets(urls: urls) }
        }
        Divider()
        Button(isMultiple ? L10n.format("Move %d Items to Trash", targets.count) : L10n.text("Move to Trash"), systemImage: "trash", role: .destructive) {
            performContextOperation(.trash, urls: urls)
        }
    }

    private func copyContextText(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func openContextItems(_ items: [FileItem]) {
        if items.count > 20 {
            let alert = NSAlert()
            alert.messageText = L10n.format("Open %d Items?", items.count)
            alert.informativeText = L10n.text("This may open many application windows.")
            alert.addButton(withTitle: L10n.text("Open"))
            alert.addButton(withTitle: L10n.text("Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        for item in items {
            if items.count > 1 && item.isNavigableDirectory { workspace?.newTab(url: item.url, select: false) }
            else { handleActivate(item) }
        }
    }

    /// macOS keeps the Trash private. In the direct download only Full Disk Access lets Shark list it, and it applies
    /// after a relaunch. The App Store build is sandboxed, so Full Disk Access is not enough: the user grants the folder.
    private var trashAccessView: some View {
        VStack(spacing: 12) {
            Image(systemName: "trash.slash")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text(L10n.text("Shark can’t read the Trash yet"))
                .font(.headline)
            #if Sparkle
            Text(L10n.text("macOS keeps the Trash private. Turn on Shark under Full Disk Access, then quit and reopen Shark. Until then you can open the Trash in Finder."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            HStack(spacing: 8) {
                Button(L10n.text("Open Full Disk Access Settings…")) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                }
                .buttonStyle(.borderedProminent)
                Button(L10n.text("Show Shark in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                Button(L10n.text("Show Trash in Finder")) { NavigationState.showTrashInFinder() }
            }
            #else
            Text(L10n.text("macOS keeps the Trash private. Choose Grant Access… and confirm the Trash folder, or use the Trash in Finder."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            HStack(spacing: 8) {
                Button(L10n.text("Grant Access...")) { Task { await navigationState.requestFolderAccess() } }
                    .buttonStyle(.borderedProminent)
                Button(L10n.text("Show Trash in Finder")) { NavigationState.showTrashInFinder() }
            }
            #endif
            Button(L10n.text("Try Again")) { Task { await navigationState.reloadCurrentDirectory() } }
                .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Download Now for items that are only in iCloud; Remove Download for items kept on this Mac.
    @ViewBuilder
    private func cloudMenuItems(_ items: [FileItem]) -> some View {
        let downloadable = items.filter { $0.cloudState == .cloudOnly }.map(\.url)
        let removable = items.filter { $0.cloudState == .synced }.map(\.url)
        if !downloadable.isEmpty {
            Button(L10n.text("Download Now"), systemImage: "icloud.and.arrow.down") { Task { await navigationState.downloadCloudItems(downloadable) } }
        }
        if !removable.isEmpty {
            Button(L10n.text("Remove Download"), systemImage: "icloud.slash") { Task { await navigationState.removeCloudDownloads(removable) } }
        }
    }

    /// Every tag in the library (checked when every item has it), New Tag… and a Tags… editor. Acts on real file metadata.
    @ViewBuilder
    private func tagMenuItems(_ items: [FileItem]) -> some View {
        Menu(L10n.text("Tags"), systemImage: "tag") {
            ForEach(TagLibrary.shared.tags, id: \.name) { tag in
                let on = items.allSatisfy { $0.tags.contains { FileTag.sameName($0.name, tag.name) } }
                Button { Task { await navigationState.toggleTag(tag, on: items) } } label: {
                    Label(tag.displayName, systemImage: on ? "checkmark.circle.fill" : "circle.fill")
                        .foregroundStyle(tag.swiftUIColor)
                }
            }
            Divider()
            Button(L10n.text("New Tag…")) {
                if let tag = TagActions.newTag() { Task { await navigationState.toggleTag(tag, on: items) } }
            }
            Button(L10n.text("Tags…")) { Task { await navigationState.editTags(items) } }
        }
    }

    /// Put Back only for items Shark trashed (it knows where they came from); Empty Trash goes through Finder.
    @ViewBuilder
    private func trashMenuItems(_ urls: [URL]) -> some View {
        if navigationState.canPutBack(urls) {
            Button(L10n.text("Put Back"), systemImage: "arrow.uturn.backward") { Task { await navigationState.putBack(urls) } }
        }
        Button(L10n.text("Empty Trash…"), systemImage: "trash.slash", role: .destructive) { Task { await navigationState.emptyTrash() } }
        if urls.isEmpty { Divider() }
    }

    /// Duplicate through Extract: the same entries, in the same order, in the item menu and the pane menu.
    @ViewBuilder
    private func fileActionItems(_ urls: [URL]) -> some View {
        Button(L10n.text("Duplicate"), systemImage: "plus.square.on.square") { performContextOperation(.duplicate, urls: urls) }
        linkMenuItem(urls)
        Button(SharkSettings.shared.askCompressionOptions ? L10n.text("Compress…") : L10n.text("Compress"), systemImage: "archivebox") {
            if SharkSettings.shared.askCompressionOptions { compressTargets = URLSheetTargets(urls: urls) }
            else { Task { await navigationState.compress(urls) } }
        }
        quickActionsMenu(urls)
        if SystemFileActions.canAirDrop(urls) { Button(L10n.text("AirDrop…"), systemImage: "airplayaudio") { SystemFileActions.airDrop(urls) } }
        if SystemFileActions.canPrint(urls) { Button(L10n.text("Print…"), systemImage: "printer") { SystemFileActions.print(urls) } }
        if urls.allSatisfy(ArchiveExtractor.isArchive) {
            if urls.count == 1, ArchiveBrowser.canBrowse(urls[0]) {
                Button(L10n.text("Show Contents"), systemImage: "list.bullet.rectangle") { ArchiveWindowController.show(urls[0]) }
            }
            Button(L10n.text("Extract Here"), systemImage: "tray.and.arrow.up") { Task { await navigationState.extract(urls) } }
            Button(urls.count == 1 ? L10n.format("Extract to “%@/”", L10n.literal(ArchiveExtractor.baseName(of: urls[0])))
                                   : L10n.text("Extract Each to Its Own Folder"), systemImage: "folder.badge.plus") {
                Task { await navigationState.extract(urls, intoFolder: true) }
            }
        }
    }

    /// Make Alias; holding Option while the menu opens swaps it for Make Symbolic Link.
    @ViewBuilder
    private func linkMenuItem(_ urls: [URL]) -> some View {
        if NSEvent.modifierFlags.contains(.option) {
            Button(L10n.text("Make Symbolic Link"), systemImage: "arrow.turn.up.right") { performContextOperation(.symlink, urls: urls) }
        } else {
            Button(L10n.text("Make Alias"), systemImage: "arrow.turn.up.right") { performContextOperation(.alias, urls: urls) }
        }
    }

    /// Rotate, Convert Image, Create PDF and Markup; each shows only for selections it can handle.
    @ViewBuilder
    private func quickActionsMenu(_ urls: [URL]) -> some View {
        let images = QuickActions.canMakeImages(urls)
        let pdf = QuickActions.canMakePDF(urls)
        if images || pdf {
            Menu(L10n.text("Quick Actions"), systemImage: "bolt") {
                if images {
                    Button(L10n.text("Rotate Left"), systemImage: "rotate.left") { runQuick(L10n.text("Rotate Left")) { try QuickActions.rotate(urls, clockwise: false) } }
                    Button(L10n.text("Rotate Right"), systemImage: "rotate.right") { runQuick(L10n.text("Rotate Right")) { try QuickActions.rotate(urls, clockwise: true) } }
                    Menu(L10n.text("Convert Image"), systemImage: "photo") {
                        ForEach([(UTType.png, "PNG"), (.jpeg, "JPEG"), (.heic, "HEIC"), (.tiff, "TIFF")], id: \.1) { type, label in
                            Button(label) { runQuick(L10n.text("Convert Image")) { try QuickActions.convert(urls, to: type) } }
                        }
                    }
                }
                if pdf {
                    Button(L10n.text("Create PDF"), systemImage: "doc.richtext") { runQuick(L10n.text("Create PDF")) { [try QuickActions.createPDF(from: urls)] } }
                    if let preview = QuickActions.previewURL() {
                        Button(L10n.text("Markup in Preview"), systemImage: "pencil.tip.crop.circle") {
                            NSWorkspace.shared.open(urls, withApplicationAt: preview, configuration: NSWorkspace.OpenConfiguration())
                        }
                    }
                }
            }
        }
    }

    private func runQuick(_ name: String, _ work: @escaping @Sendable () throws -> [URL]) {
        Task {
            do {
                let created = try await Task.detached { try work() }.value
                FileUndoService.shared.record(.create(urls: created, name: name))
                navigationState.selectedItemIDs = Set(created)
            } catch { navigationState.operationError = error.localizedDescription }
            await navigationState.reloadCurrentDirectory()
        }
    }

    private enum ContextOperation { case duplicate, trash, alias, symlink }
    private func performContextOperation(_ operation: ContextOperation, urls: [URL]) {
        guard !urls.isEmpty else { return }
        Task {
            do {
                switch operation {
                case .duplicate:
                    let created = try await FileOperationsService.shared.duplicate(items: urls)
                    FileUndoService.shared.record(.create(urls: created, name: L10n.text("Duplicate")))
                case .alias, .symlink:
                    let created = try await FileOperationsService.shared.makeLinks(items: urls, symbolic: operation == .symlink)
                    FileUndoService.shared.record(.create(urls: created, name: L10n.text(operation == .symlink ? "Make Symbolic Link" : "Make Alias")))
                case .trash:
                    let restored = try await FileOperationsService.shared.trash(items: urls)
                    FileUndoService.shared.record(.trash(restorations: restored))
                    navigationState.selectedItemIDs.subtract(urls)
                }
            } catch { navigationState.operationError = error.localizedDescription }
            await navigationState.reloadCurrentDirectory()
        }
    }

    /// View, Sort By and Group By for a click on empty space with nothing selected, as in Finder.
    @ViewBuilder
    private var folderViewMenus: some View {
        Divider()
        Menu(L10n.text("View"), systemImage: navigationState.viewMode.iconName) {
            ForEach(ViewMode.allCases) { mode in
                Toggle(L10n.text(mode.rawValue), isOn: Binding(get: { navigationState.viewMode == mode }, set: { if $0 { navigationState.viewMode = mode } }))
            }
        }
        Menu(L10n.text("Sort By"), systemImage: "arrow.up.arrow.down") {
            ForEach(SortField.allCases) { field in
                Toggle(L10n.text(field.rawValue), isOn: Binding(get: { navigationState.sortField == field }, set: { if $0 { navigationState.sortField = field } }))
            }
            Divider()
            Toggle(L10n.text("Ascending"), isOn: Binding(get: { navigationState.sortAscending }, set: { navigationState.sortAscending = $0 }))
        }
        Menu(L10n.text("Group By"), systemImage: "square.grid.3x1.below.line.grid.1x2") {
            ForEach(GroupField.allCases) { field in
                Toggle(L10n.text(field.rawValue), isOn: Binding(get: { navigationState.groupField == field }, set: { if $0 { navigationState.groupField = field } }))
            }
        }
    }

    @ViewBuilder
    private var directoryBackgroundContextMenu: some View {
        // Same actions, labels and icons as the item menu, applied to the current selection.
        let selected = navigationState.selectedItems
        let urls = selected.map(\.url)
        let count = selected.count
        // On a server only what works there is offered (UI-SPEC section 8).
        let remote = navigationState.isRemote

        if count > 0 {
            Button(count == 1 ? L10n.text("Open") : L10n.format("Open %d Items", count), systemImage: "arrow.up.forward.app") {
                openContextItems(selected)
            }
            Button(L10n.text("Quick Look"), systemImage: "eye") { QuickLookCoordinator.shared.toggleQuickLook(for: urls) }
            if !remote {
                Button(L10n.text("Show in Finder"), systemImage: "folder") { NSWorkspace.shared.activateFileViewerSelecting(urls) }
                if navigationState.isTrashFolder { trashMenuItems(urls) }
                cloudMenuItems(selected)
                tagMenuItems(selected)
            }
            Divider()
            Button(L10n.text("Cut"), systemImage: "scissors") { FileClipboardService.shared.cut(urls) }
            Button(L10n.text("Copy"), systemImage: "doc.on.doc") { FileClipboardService.shared.copy(urls) }
            if !remote || count == 1 {
                Divider()
                Button(count == 1 ? L10n.text("Rename") : L10n.text("Batch Rename…"), systemImage: "pencil") {
                    if count == 1, let only = selected.first { navigationState.startRenaming(url: only.url) }
                    else { contextRenameItems = selected; showingBatchRenameSheet = true }
                }
            }
            if !remote {
                fileActionItems(urls)
                Divider()
                Button(count == 1 ? L10n.text("Move to Trash") : L10n.format("Move %d Items to Trash", count), systemImage: "trash", role: .destructive) {
                    performContextOperation(.trash, urls: urls)
                }
            }
            if remote {
                Divider()
                deletePermanentlyButton(selected)
            }
            Divider()
        }

        if navigationState.isTrashFolder && count == 0 { trashMenuItems([]) }
        Button(L10n.text("New Folder"), systemImage: "folder.badge.plus") { showingNewItemSheet = .folder }
        if !remote { Button(L10n.text("New File"), systemImage: "doc.badge.plus") { showingNewItemSheet = .file } }
        if FileClipboardService.shared.hasItemsToPaste {
            Button(L10n.text("Paste"), systemImage: "doc.on.clipboard") { Task { await navigationState.paste() } }
        }
        Divider()
        TerminalMenuItems(url: navigationState.currentURL, workspace: workspace, source: navigationState)
        Button(L10n.text("Reload"), systemImage: "arrow.clockwise") {
            Task { await navigationState.reloadCurrentDirectory() }
        }
        #if Sparkle
        if remote {
            Button(L10n.text("Add to Sidebar"), systemImage: "sidebar.left") { addServerFolderToSidebar(navigationState.currentURL) }
        }
        #endif
        Button(navigationState.showHiddenFiles ? L10n.text("Hide Hidden Files") : L10n.text("Show Hidden Files"),
               systemImage: navigationState.showHiddenFiles ? "eye.slash" : "eye") {
            navigationState.showHiddenFiles.toggle()
        }
        if count == 0 { folderViewMenus }
        Divider()
        Menu(L10n.text("Copy Path"), systemImage: "link") {
            Button(L10n.text("Full Path")) {
                copyContextText(count > 0 ? urls.map(\.path).joined(separator: "\n") : navigationState.currentURL.path)
            }
            Button(L10n.text("POSIX Quoted Path")) {
                copyContextText(count > 0 ? urls.map { $0.path.shellQuoted }.joined(separator: " ") : navigationState.currentURL.path.shellQuoted)
            }
        }
    }
}

extension String {

    /// Elides the middle so long names keep their start and ending (e.g. the extension) in compact menus.
    func middleTruncated(to limit: Int) -> String {
        guard limit > 1, count > limit else { return self }
        let head = limit / 2
        return prefix(head) + "…" + suffix(limit - 1 - head)
    }
}

extension FileItem {
    /// What a cell says besides its name. The cell hides its children, so the tag dots and cloud badge
    /// are spoken here instead.
    var accessibilityValue: String {
        var parts = [isDirectory ? "Folder" : kindDescription]
        if !tags.isEmpty { parts.append(TagDots.label(tags)) }
        if let cloud = CloudBadge.description(for: self) { parts.append(cloud) }
        return parts.joined(separator: ", ")
    }
}

extension View {
    /// Makes a custom file cell readable and openable with VoiceOver.
    func fileItemAccessibility(_ item: FileItem, isSelected: Bool, isRenaming: Bool = false, onOpen: @escaping () -> Void) -> some View {
        // While renaming, the text field inside must stay reachable.
        accessibilityElement(children: isRenaming ? .contain : .ignore)
            .accessibilityLabel(item.name)
            .accessibilityValue(item.accessibilityValue)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { onOpen() }
    }
}

extension NSEvent {
    /// Modifiers of the event being handled, falling back to the hardware state; unlike `modifierFlags`
    /// this reflects the flags the click or key press itself carried.
    static var clickModifiers: ModifierFlags { NSApp.currentEvent?.modifierFlags ?? modifierFlags }
}

/// Its own view so a selection or loading change redraws only the bar, not the whole listing.
private struct DirectoryStatusBar: View {
    @Bindable var navigationState: NavigationState
    let diskSpaceSummary: String?
    @AppStorage("statusBarTipsEnabled") private var statusBarTipsEnabled = true

    /// What a remote pane is waiting for, if anything.
    private var remoteStatus: String? {
        #if Sparkle
        guard let server = SFTPLocation(url: navigationState.currentURL)?.server else { return nil }
        if SFTPConnections.shared.state(for: server) == .connecting, !navigationState.items.isEmpty {
            return L10n.text("Reconnecting…")
        }
        if navigationState.isLoading { return L10n.text("Reading folder from the server…") }
        #endif
        return nil
    }

    var body: some View {
        HStack(spacing: 12) {
            let total = navigationState.items.count
            let filtered = navigationState.filteredAndSortedItems.count
            let selectedCount = navigationState.selectedItemIDs.count

            HStack(spacing: 6) {
                if navigationState.isShowingSearchResults {
                    Text(L10n.items(filtered))
                    if navigationState.isSearching {
                        ProgressView().controlSize(.mini)
                        Text(L10n.text("Searching…"))
                    }
                    if let status = navigationState.searchStatus { Text("• " + status) }
                } else if !navigationState.filterText.isEmpty {
                    Text(L10n.format("%d of %d", filtered, total))
                } else {
                    Text(L10n.items(total))
                }

                if selectedCount > 0 {
                    let selectedText = L10n.format("%d selected", selectedCount)
                    let sizeStr: String? = navigationState.isCalculatingSelection()
                        ? L10n.text("Calculating…")
                        : navigationState.selectedTotalSize.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
                    Text("• " + (sizeStr.map { L10n.format("%@ (%@)", selectedText, $0) } ?? selectedText))
                        .foregroundStyle(.primary)
                }

                // A server reports no free space.
                if let diskSpaceSummary, !navigationState.isRemote {
                    Text("• \(diskSpaceSummary)")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)

#if Sparkle
            TransferStatusView(transfers: navigationState.transfers + SFTPTransfers.shared.operations)
#else
            TransferStatusView(transfers: navigationState.transfers)
#endif

            if let total = navigationState.loadingTotal {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    // A remembered listing shown in full is being checked, not loaded.
                    Text(navigationState.items.count < total
                         ? L10n.format("Loading %d of %d…", navigationState.items.count, total)
                         : L10n.text("Updating…"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            if let status = remoteStatus {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(status)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            if let title = navigationState.activeOperationTitle {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(title)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    if let cancel = navigationState.cancelActiveOperation {
                        Button(action: cancel) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(L10n.text("Stop"))
                        .accessibilityLabel(L10n.format("Stop: %@", title))
                    }
                }
            }

            Spacer(minLength: 0)

            if statusBarTipsEnabled, navigationState.selectedItemIDs.isEmpty,
               navigationState.activeOperationTitle == nil, let tip = navigationState.statusBarTip {
                ViewThatFits(in: .horizontal) {
                    Text("💡 " + tip.localizedText())
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                    Color.clear.frame(width: 0, height: 0)
                }
                .layoutPriority(-1)
            }

            if navigationState.viewMode == .grid || navigationState.viewMode == .mosaic {
                HStack(spacing: 6) {
                    Image(systemName: "photo")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)

                    Slider(value: $navigationState.iconSize, in: 48...192, step: 8)
                        .frame(width: 100)

                    Image(systemName: "photo.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .themedBar()
        .overlay(Divider(), alignment: .top)
    }
}
