import SwiftUI
import AppKit
import SwiftTerm

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    let workspace: WorkspaceState
    var showMainWindow: (() -> Void)?
    @Published var folderOpenError: String?
    private var sessionStore: SessionStore?

    override init() {
        AppLocalization.configureAtStartup()
        SharkSettings.shared.applyAppearance()
        FolderViewStore.shared = FolderViewStore()
        let store = SessionStore()
        if let restored = store.restore() {
            self.workspace = restored
        } else {
            self.workspace = WorkspaceState()
        }
        self.sessionStore = store
        super.init()
    }

    /// Handlers must exist before launch finishes: a Reveal sent to a cold-started Shark arrives immediately.
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Reveal / select events from the system's file viewer (NSFileViewer) and Finder-style scripts.
        for (eventClass, eventID) in [("misc", "mvis"), ("core", "slct")] {
            NSAppleEventManager.shared().setEventHandler(
                self,
                andSelector: #selector(handleRevealEvent(_:withReply:)),
                forEventClass: fourCharCode(eventClass),
                andEventID: fourCharCode(eventID))
        }
    }

    /// Apple event class and ID codes are four ASCII characters packed into a UInt32.
    private func fourCharCode(_ code: String) -> UInt32 {
        code.utf8.reduce(0) { $0 << 8 | UInt32($1) }
    }

    @objc private func handleRevealEvent(_ event: NSAppleEventDescriptor, withReply reply: NSAppleEventDescriptor) {
        guard let target = event.paramDescriptor(forKeyword: keyDirectObject) else { return }
        let urls = Self.fileURLs(in: target)
        guard !urls.isEmpty else { return }
        workspace.reveal(urls)
        showMainWindow?()
        NSApp.activate(ignoringOtherApps: true)
    }

    /// File URLs in an Apple event parameter, which may be one item or a list.
    static func fileURLs(in descriptor: NSAppleEventDescriptor) -> [URL] {
        guard descriptor.numberOfItems > 0, descriptor.descriptorType == typeAEList else {
            return descriptor.coerce(toDescriptorType: typeFileURL)?.fileURLValue.map { [$0] } ?? []
        }
        return (1...descriptor.numberOfItems).compactMap {
            descriptor.atIndex($0)?.coerce(toDescriptorType: typeFileURL)?.fileURLValue
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        SharkSettings.shared.applyAppearance()
        // Start debounced autosave
        sessionStore?.startAutosave(workspace)
        SideButtonNavigation.install(workspace: workspace)
        // Install drag operation patcher (move by default, copy with + only when holding Alt)
        DragOperationPatcher.install()
        // Initialize Firebase Analytics & Crashlytics
        TelemetryService.shared.initialize()
        UpdateChecker.checkAutomatically()
        NameIndex.shared.start()
        DispatchQueue.global(qos: .utility).async { ArchiveBrowser.removeStaleTempItems() }
        #if Sparkle
        // ssh prompts (password, passphrase, host key) are answered through Shark's own sheets.
        Task { await SFTPService.shared.setAskpassHandler(AskpassBroker.shared) }
        #endif
        // Forget Put Back records for items that left the Trash while Shark was closed.
        Task.detached(priority: .utility) { TrashRecordStore.shared.prune(trashFolder: TrashLocation.userTrash) }
        #if DEBUG
        // SwiftUI puts every CommandMenu before Window and Help, and rebuilds the menu bar now and then.
        // Keep Debug at the far right, out of the way of the real menus.
        NotificationCenter.default.addObserver(forName: NSApplication.didUpdateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                guard let menu = NSApp.mainMenu, let item = menu.item(withTitle: "Debug"),
                      menu.items.last !== item else { return }
                menu.removeItem(item)
                menu.addItem(item)
            }
        }
        #endif
    }

    #if Sparkle
    /// Unsent edits and unfinished transfers would be cut short, so quitting asks first (UI-SPEC section 10).
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if let prompt = RemoteEditCache.quitPrompt(pending: RemoteEditCache.shared.pendingCount,
                                                   transfers: SFTPTransfers.shared.unfinishedCount) {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = prompt.title
            alert.informativeText = prompt.body
            // Cancel is first, so it is the default and answers Esc.
            alert.addButton(withTitle: L10n.text("Cancel"))
            alert.addButton(withTitle: L10n.text("Quit Anyway")).hasDestructiveAction = true
            if alert.runModal() != .alertSecondButtonReturn { return .terminateCancel }
        }
        // Stopped jobs clean up over their connections, so the app waits for them before it goes.
        Task { @MainActor in
            await SFTPConnections.shared.shutDown()
            RemoteEditCache.shared.clear()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
    #endif

    func applicationWillTerminate(_ notification: Notification) {
        // Flush final snapshot immediately
        sessionStore?.saveNow(workspace)
        FolderViewStore.shared?.saveNow()
        NameIndex.shared.stop()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        // Open events provide sandbox access. Persist that grant for restored tabs when possible.
        if SecurityScopedBookmarkManager.shared.isSandboxed {
            for url in urls where url.isFileURL {
                _ = try? SecurityScopedBookmarkManager.shared.saveBookmark(for: url)
            }
        }
        // Files and packages are revealed in their folder, which is what a file viewer is asked to do.
        let rejected = workspace.reveal(workspace.openExternalFolders(urls))
        if !rejected.isEmpty {
            folderOpenError = "Shark could not open that location. Check that it exists and that Shark has permission to access it."
        }
        showMainWindow?()
        application.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow?()
        return true
    }
}

/// Started by `Launcher`, which is the process entry point.
struct SharkApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var onboarding = OnboardingState()
    @AppStorage(AppLocalization.preferenceKey) private var languagePreference = AppLanguage.system.rawValue
    // Appearance is NSApp.appearance (SharkSettings.applyAppearance), which every window inherits.
    // Don't use .preferredColorScheme here: once it pins .light, going back to nil never unpins the window.

    var body: some Scene {
        // One window: the menu commands and the session drive a single WorkspaceState, so a second
        // window would only mirror the first one's tabs. Use tabs (⌘T) for more locations.
        Window("Shark", id: "main") {
            MainWindowView(appDelegate: appDelegate, onboarding: onboarding)
                .environment(\.locale, AppLocalization.locale)
                .environment(\.layoutDirection, AppLocalization.layoutDirection)
                .frame(minWidth: 850, minHeight: 550)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            SidebarCommands()
            TabCommands(workspace: appDelegate.workspace)
            ExplorerCommands(workspace: appDelegate.workspace)
            HelpCommands(onboarding: onboarding)
        }

        Window("Shark Help", id: "help") {
            HelpView()
                .environment(\.locale, AppLocalization.locale)
                .environment(\.layoutDirection, AppLocalization.layoutDirection)
        }

        Window(L10n.text("Connect to Server"), id: "connect-server") {
            ConnectToServerView(workspace: appDelegate.workspace)
                .environment(\.locale, AppLocalization.locale)
                .environment(\.layoutDirection, AppLocalization.layoutDirection)
        }
        .windowResizability(.contentSize)

        Settings {
            SettingsView()
                .environment(\.locale, AppLocalization.locale)
                .environment(\.layoutDirection, AppLocalization.layoutDirection)
        }
    }
}

private struct MainWindowView: View {
    @ObservedObject var appDelegate: AppDelegate
    @Bindable var onboarding: OnboardingState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ContentView(workspaceState: appDelegate.workspace)
            .onAppear {
                appDelegate.showMainWindow = { openWindow(id: "main") }
            }
            .task {
                await Task.yield()
                onboarding.presentIfNeeded()
            }
            .sheet(isPresented: $onboarding.isPresented) { OnboardingView() }
            .sheet(isPresented: $onboarding.isWhatsNewPresented) { WhatsNewView() }
            .alert("Couldn’t Open Folder", isPresented: Binding(
                get: { appDelegate.folderOpenError != nil },
                set: { if !$0 { appDelegate.folderOpenError = nil } }
            )) {
                Button("OK") { appDelegate.folderOpenError = nil }
            } message: {
                Text(appDelegate.folderOpenError ?? "")
            }
    }
}

struct HelpCommands: Commands {
    let onboarding: OnboardingState
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openURL) private var openURL

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Shark") {
                AppLinks.showAboutPanel()
            }
        }

        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { UpdateChecker.checkNow() }
        }

        CommandGroup(replacing: .help) {
            Button("What’s New in Shark") {
                openWindow(id: "main")
                onboarding.showWhatsNew()
            }

            Button("Shark Help") { openWindow(id: "help") }
                .shortcut(.sharkHelp)

            Divider()

            Button(L10n.text("Share Shark with Friends…")) {
                EngagementPromptService.shared.shareShark()
            }

            if UpdateChecker.isAppStoreInstall {
                Button(L10n.text("Rate Shark on Mac App Store…")) {
                    EngagementPromptService.shared.rateDirectly()
                }
            }

            Button(L10n.text("Request a Feature / Report a Bug…")) {
                openURL(AppLinks.feedback)
            }

            Divider()

            Button("Shark Website") {
                openURL(AppLinks.website)
            }

            Button("Source Code on GitHub") {
                openURL(AppLinks.repository)
            }

            Button("About Andrew Nasef") {
                openURL(AppLinks.author)
            }
        }

        #if DEBUG
        // Developer-only: compiled out of release builds (scripts/package.sh builds -c release).
        CommandMenu("Debug") {
            Button("Show Welcome") {
                openWindow(id: "main")
                onboarding.show()
            }
            Button("Show What’s New") {
                openWindow(id: "main")
                onboarding.showWhatsNew()
            }
            Button("Show What’s New on Next Launch") { onboarding.forgetWhatsNew() }

            Divider()

            Button("Show Rating Prompt") {
                EngagementPromptService.shared.simulatePrompt(.rateAppStore)
            }
            Button("Show Share Prompt") {
                EngagementPromptService.shared.simulatePrompt(.shareWithFriends)
            }

            Divider()

            Button("Open Features Page") { openURL(AppLinks.features) }
        }
        #endif
    }
}

/// Sends an editing action to the focused text field or terminal instead of the file list.
/// The Edit menu's ⌘X/⌘C/⌘V/⌘A/⌘Z/⌘⌫ are file commands here, and menu key equivalents reach the
/// menu before the field editor, so without this they would move or trash files while typing.
@MainActor
func forwardToTextEditor(_ action: Selector) -> Bool {
    guard let responder = (NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first(where: { $0.isVisible }))?.firstResponder,
          responder is NSText || responder is SwiftTerm.TerminalView else { return false }
    // Even an unsupported editing action belongs to this responder. Falling through would
    // turn (for example) an unavailable terminal Undo into an unrelated file undo.
    _ = NSApp.sendAction(action, to: nil, from: nil)
    return true
}

struct ExplorerCommands: Commands {
    let workspace: WorkspaceState
    @Environment(\.openWindow) private var openWindow

    private var nav: NavigationState {
        workspace.activeNavigationState
    }

    #if Sparkle
    /// The active pane is on a server that is connected or connecting.
    private var canDisconnectFromServer: Bool {
        guard let server = SFTPLocation(url: nav.currentURL)?.server else { return false }
        let state = SFTPConnections.shared.state(for: server)
        return state == .connected || state == .connecting
    }
    #endif

    /// Focuses the toolbar filter; if the user removed it from the toolbar, asks for the text instead.
    private func findInCurrentFolder(scope: SearchScope = .standard) {
        // This Mac starts from the folder; it replaces a tag or Recents view instead of being ignored by it.
        // A server folder only filters by name, so a wider scope is ignored there.
        if scope != .standard, !nav.isRemote { nav.endSearch(); nav.searchScope = scope }
        let window = NSApp.keyWindow ?? NSApp.mainWindow
        if window?.toolbar?.items.contains(where: { $0.itemIdentifier.rawValue == "search" }) == true {
            workspace.searchFocusRequest += 1
            return
        }
        let alert = NSAlert()
        alert.messageText = L10n.format("Search %@", nav.searchScope.title)
        let field = NSTextField(string: nav.filterText)
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        alert.accessoryView = field
        alert.addButton(withTitle: L10n.text("Search"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn { nav.filterText = field.stringValue }
    }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Tab") {
                workspace.newTab(placement: .end)
            }
            .shortcut(.newTab)

            Button("New Folder") {
                nav.requestedNewItemType = .folder
            }
            .shortcut(.newFolder)

            // Menu items a server cannot honour are left out, not disabled; a hidden item gives up its shortcut.
            if !nav.isRemote {
                Button("New File") {
                    nav.requestedNewItemType = .file
                }
                .shortcut(.newFile)
            }

            Divider()

            Button("Open Selected") {
                if let first = nav.selectedItems.first {
                    #if Sparkle
                    // A file on a server is fetched and edited through the cache; it is not a path on this Mac.
                    if first.isRemote, !first.isDirectory, let location = SFTPLocation(url: first.url) {
                        Task {
                            // A link to a folder opens as that folder.
                            if first.isSymlink, await nav.openRemoteSymlink(first) { return }
                            guard nav.remoteFailure == nil else { return }
                            do { try await RemoteEditCache.shared.open(location) } catch {
                                nav.operationError = RemoteFailure.transferReason(error)
                            }
                        }
                        return
                    }
                    #endif
                    if first.isDirectory {
                        nav.navigateTo(first.url)
                    } else if let folder = first.aliasedFolder {
                        nav.navigateTo(folder)
                    } else {
                        // A cloud-only file is fetched from iCloud first, as on double-click.
                        Task { if await nav.ensureDownloaded(first.url) { RecentItems.record(first.url); NSWorkspace.shared.open(first.url) } }
                    }
                }
            }
            .shortcut(.openSelected)
            .disabled(nav.selectedItemIDs.isEmpty)

            if nav.isRemote {
                // No Trash on a server: the same shortcut slot deletes for good, after asking.
                Button(L10n.text("Delete Permanently…")) {
                    // In a rename or filter field ⌘⌫ edits the text, as it does on the Mac.
                    if forwardToTextEditor(#selector(NSResponder.deleteToBeginningOfLine(_:))) { return }
                    Task { await nav.deleteSelectedPermanently() }
                }
                .shortcut(.moveToTrash)
                .disabled(nav.selectedItemIDs.isEmpty)
            } else {
                Button("Move to Trash") {
                    if forwardToTextEditor(#selector(NSResponder.deleteToBeginningOfLine(_:))) { return }
                    Task { await nav.trashSelected() }
                }
                .shortcut(.moveToTrash)
            }
        }

        CommandGroup(after: .toolbar) {
            // Menu homes for toolbar commands, so removing a toolbar item never removes the command.
            Menu(L10n.text("Sort By")) {
                ForEach(SortField.allCases) { field in
                    Toggle(L10n.text(field.rawValue), isOn: Binding(get: { nav.sortField == field }, set: { if $0 { nav.sortField = field } }))
                }
                Divider()
                Toggle(L10n.text("Ascending"), isOn: Binding(get: { nav.sortAscending }, set: { nav.sortAscending = $0 }))
            }
            if !nav.isRemote {
                Button(L10n.text("Share…")) {
                    let urls = nav.selectedItems.map(\.url)
                    guard !urls.isEmpty, let view = (NSApp.keyWindow ?? NSApp.mainWindow)?.contentView else { return }
                    NSSharingServicePicker(items: urls).show(relativeTo: CGRect(x: view.bounds.midX, y: view.bounds.maxY - 40, width: 1, height: 1), of: view, preferredEdge: .minY)
                }
                .shortcut(.share)
                .disabled(nav.selectedItemIDs.isEmpty)
                Button(L10n.text("AirDrop…")) { SystemFileActions.airDrop(nav.selectedItems.map(\.url)) }
                    .shortcut(.airDrop)
                    .disabled(!SystemFileActions.canAirDrop(nav.selectedItems.map(\.url)))
                Button(L10n.text("Save Search as Smart Folder…")) {
                    if let name = SmartFolderStore.askName(title: L10n.text("Smart Folder Name"), initial: nav.filterText) {
                        nav.saveSmartFolder(named: name)
                    }
                }
                .shortcut(.saveSmartFolder)
                .disabled(!nav.canSaveSmartFolder)
            }
            Button(L10n.text("Customize Toolbar…")) {
                (NSApp.keyWindow ?? NSApp.mainWindow)?.toolbar?.runCustomizationPalette(nil)
            }
            .shortcut(.customizeToolbar)
        }

        CommandGroup(after: .textEditing) {
            Button(L10n.text("Find…")) { findInCurrentFolder() }
                .shortcut(.find)
            if !nav.isRemote {
                Button(L10n.text("Search This Mac…")) { findInCurrentFolder(scope: .thisMac) }
                    .shortcut(.searchThisMac)
            }
        }

        CommandGroup(replacing: .undoRedo) {
            // Not disabled when the file history is empty: text fields still need ⌘Z.
            Button(FileUndoService.shared.currentUndoDescription.map { L10n.format("Undo: %@", $0) } ?? L10n.text("Undo")) {
                if forwardToTextEditor(Selector(("undo:"))) { return }
                Task { await nav.undo() }
            }
            .shortcut(.undo)

            Button(FileUndoService.shared.currentRedoDescription.map { L10n.format("Redo: %@", $0) } ?? L10n.text("Redo")) {
                if forwardToTextEditor(Selector(("redo:"))) { return }
                Task { await nav.redo() }
            }
            .shortcut(.redo)
        }

        CommandGroup(replacing: .pasteboard) {
            // Never disabled: with a text field focused these edit its text instead.
            Button("Cut") {
                if forwardToTextEditor(#selector(NSText.cut(_:))) { return }
                nav.cutSelected()
            }
            .shortcut(.cut)

            Button("Copy") {
                if forwardToTextEditor(#selector(NSText.copy(_:))) { return }
                // In a Photo Viewer, ⌘C copies the photo on screen, not the file selected in the folder window.
                if let viewer = PhotoViewerWindowController.keyViewer { viewer.state.copyImage(); return }
                nav.copySelected()
            }
            .shortcut(.copy)

            Button("Paste") {
                if forwardToTextEditor(#selector(NSText.paste(_:))) { return }
                Task { await nav.paste() }
            }
            .shortcut(.paste)

            Button("Select All") {
                if forwardToTextEditor(#selector(NSText.selectAll(_:))) { return }
                nav.selectAll()
            }
            .shortcut(.selectAll)

            Divider()

            Button("Rename") {
                if let first = nav.selectedItems.first {
                    nav.startRenaming(url: first.url)
                }
            }
            .shortcut(.rename)
            .disabled(nav.selectedItemIDs.isEmpty)
        }

        CommandMenu("Go") {
            Button("Back") {
                if forwardToTextEditor(#selector(NSResponder.moveWordLeft(_:))) { return }
                nav.goBack()
            }
            .shortcut(.back)
            .disabled(!nav.canGoBack)

            Button("Forward") {
                if forwardToTextEditor(#selector(NSResponder.moveWordRight(_:))) { return }
                nav.goForward()
            }
            .shortcut(.forward)
            .disabled(!nav.canGoForward)

            Button("Enclosing Folder") {
                if forwardToTextEditor(#selector(NSResponder.moveToBeginningOfDocument(_:))) { return }
                nav.goUp()
            }
            .shortcut(.enclosingFolder)
            .disabled(!nav.canGoUp)

            Button("Focus Address Bar") {
                nav.isEditingPath = true
            }
            .shortcut(.focusAddressBar)

            Button("Go to Folder...") {
                nav.isEditingPath = true
            }
            .shortcut(.goToFolder)

            Divider()

            let home = FileManager.default.homeDirectoryForCurrentUser
            Button("Home") {
                nav.navigateTo(home)
            }
            .shortcut(.home)

            Button("Desktop") {
                let url = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first ?? home.appendingPathComponent("Desktop")
                nav.navigateTo(url)
            }
            .shortcut(.desktop)

            Button("Documents") {
                let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? home.appendingPathComponent("Documents")
                nav.navigateTo(url)
            }
            .shortcut(.documents)

            Button("Downloads") {
                let url = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? home.appendingPathComponent("Downloads")
                nav.navigateTo(url)
            }
            .shortcut(.downloads)

            Button("Applications") {
                nav.navigateTo(URL(fileURLWithPath: "/Applications"))
            }
            .shortcut(.applications)

            Button("Computer") {
                nav.navigateTo(URL(fileURLWithPath: "/"))
            }
            .shortcut(.computer)

            Button("Connect to Server…") { openWindow(id: "connect-server") }
                .shortcut(.connectToServer)

            #if Sparkle
            Button("Disconnect from Server") {
                // Asks first when files are still copying to it.
                if let server = SFTPLocation(url: nav.currentURL)?.server {
                    Task { await SFTPConnections.shared.disconnect(server) }
                }
            }
            .shortcut(.disconnectFromServer)
            .disabled(!canDisconnectFromServer)
            #endif

            Divider()

            if !RecentFoldersService.shared.recentFolders.isEmpty {
                Menu("Recent Folders") {
                    ForEach(Array(RecentFoldersService.shared.recentFolders.prefix(10)), id: \.self) { url in
                        Button(url.lastPathComponent.isEmpty ? "/" : url.lastPathComponent) {
                            nav.navigateTo(url)
                        }
                    }
                }
            }

            if !RecentFoldersService.shared.frequentFolders.isEmpty {
                Menu("Frequent Folders") {
                    ForEach(Array(RecentFoldersService.shared.frequentFolders.prefix(10)), id: \.self) { url in
                        Button(url.lastPathComponent.isEmpty ? "/" : url.lastPathComponent) {
                            nav.navigateTo(url)
                        }
                    }
                }
            }
        }

        CommandGroup(after: .sidebar) {
            Button("Command Palette...") {
                workspace.toggleCommandPalette()
            }
            .shortcut(.commandPalette)

            Divider()

            Button { nav.viewMode = .grid } label: {
                Label("as Icons", systemImage: ViewMode.grid.iconName)
            }
            .shortcut(.asIcons)

            Button { nav.viewMode = .details } label: {
                Label("as List", systemImage: ViewMode.details.iconName)
            }
            .shortcut(.asList)

            Button { nav.viewMode = .compact } label: {
                Label("as Columns", systemImage: ViewMode.compact.iconName)
            }
            .shortcut(.asColumns)

            Button { nav.viewMode = .gallery } label: {
                Label("as Gallery", systemImage: ViewMode.gallery.iconName)
            }
            .shortcut(.asGallery)

            Button { nav.viewMode = .diskUsage } label: {
                Label("as Disk Usage", systemImage: ViewMode.diskUsage.iconName)
            }
            .shortcut(.asDiskUsage)

            Button { nav.viewMode = .mosaic } label: {
                Label("as Mosaic", systemImage: ViewMode.mosaic.iconName)
            }
            .shortcut(.asMosaic)

            Divider()

            Button(nav.isBottomPathBarVisible ? "Hide Path Bar" : "Show Path Bar") {
                nav.isBottomPathBarVisible.toggle()
            }
            .shortcut(.togglePathBar)

            Button("Toggle Dual Split View") {
                workspace.toggleSplit()
            }
            .shortcut(.toggleSplit)

            Button("Split Right") { workspace.splitActivePane(.horizontal) }
                .shortcut(.splitRight)

            Button("Split Down") { workspace.splitActivePane(.vertical) }
                .shortcut(.splitDown)

            // Not disabled with one pane: menu state isn't refreshed when a pane splits, so the shortcut
            // would stay dead until the menu opened. Both do nothing with a single pane.
            Button("Close Pane") { workspace.closeActivePane() }
                .shortcut(.closePane)

            Button("Next Pane") { workspace.toggleActivePane() }
                .shortcut(.nextPane)

            Button("Toggle Terminal Drawer") {
                workspace.isTerminalVisible.toggle()
            }
            .shortcut(.toggleTerminal)

            Button(nav.showHiddenFiles ? "Hide Hidden Files" : "Show Hidden Files") {
                nav.showHiddenFiles.toggle()
            }
            .shortcut(.toggleHiddenFiles)

            Divider()

            Button("Zoom In") {
                nav.zoomIn()
            }
            .shortcut(.zoomIn)

            Button("Zoom Out") {
                nav.zoomOut()
            }
            .shortcut(.zoomOut)

            Button("Actual Size") {
                nav.resetZoom()
            }
            .shortcut(.actualSize)

            Divider()

            Button("Use as Defaults") {
                FolderViewStore.shared?.useAsDefaults(nav.viewSettings)
            }
            .shortcut(.useAsDefaults)
        }
    }
}

struct TabCommands: Commands {
    let workspace: WorkspaceState

    var body: some Commands {
        CommandGroup(replacing: .printItem) {
            Button(L10n.text("Print…")) { SystemFileActions.printSelection(workspace.activeNavigationState.selectedItems.map(\.url)) }
                .shortcut(.print)
        }

        CommandGroup(replacing: .saveItem) {
            Button("Close Tab") {
                if workspace.activeTab.isLocked { NSSound.beep(); return }
                workspace.closeTab(id: workspace.activeTabID)
            }
            .shortcut(.closeTab)

            Button("Close Window") {
                NSApp.keyWindow?.performClose(nil)
            }
            .shortcut(.closeWindow)
        }

        CommandMenu("Tab") {
            Button("Reopen Closed Tab") {
                workspace.reopenClosedTab()
            }
            .shortcut(.reopenClosedTab)
            .disabled(workspace.closedTabs.isEmpty)

            if workspace.closedTabs.isEmpty {
                Button("Recently Closed") {}
                    .disabled(true)
            } else {
                Menu("Recently Closed") {
                    ForEach(Array(workspace.closedTabs.enumerated()), id: \.offset) { idx, closed in
                        Button(closed.tab.primary.url.lastPathComponent.isEmpty ? "Macintosh HD" : closed.tab.primary.url.lastPathComponent) {
                            workspace.reopenClosedTab(at: idx)
                        }
                    }
                }
            }

            Divider()

            Button("Show Next Tab") {
                workspace.nextTab()
            }
            .shortcut(.nextTab)

            Button("Show Previous Tab") {
                workspace.previousTab()
            }
            .shortcut(.previousTab)

            Group {
                Button("Select Tab 1") { workspace.selectTab(number: 1) }
                    .shortcut(.selectTab1)
                Button("Select Tab 2") { workspace.selectTab(number: 2) }
                    .shortcut(.selectTab2)
                Button("Select Tab 3") { workspace.selectTab(number: 3) }
                    .shortcut(.selectTab3)
                Button("Select Tab 4") { workspace.selectTab(number: 4) }
                    .shortcut(.selectTab4)
                Button("Select Tab 5") { workspace.selectTab(number: 5) }
                    .shortcut(.selectTab5)
                Button("Select Tab 6") { workspace.selectTab(number: 6) }
                    .shortcut(.selectTab6)
                Button("Select Tab 7") { workspace.selectTab(number: 7) }
                    .shortcut(.selectTab7)
                Button("Select Tab 8") { workspace.selectTab(number: 8) }
                    .shortcut(.selectTab8)
                Button("Select Last Tab") { workspace.selectTab(number: 9) }
                    .shortcut(.selectLastTab)
            }

            Divider()

            Button("Move Tab Left") {
                workspace.moveTab(id: workspace.activeTabID, by: -1)
            }
            .shortcut(.moveTabLeft)
            .disabled(!workspace.canMoveTab(id: workspace.activeTabID, by: -1))

            Button("Move Tab Right") {
                workspace.moveTab(id: workspace.activeTabID, by: 1)
            }
            .shortcut(.moveTabRight)
            .disabled(!workspace.canMoveTab(id: workspace.activeTabID, by: 1))

            Divider()

            Button(workspace.activeTab.isPinned ? "Unpin Tab" : "Pin Tab") {
                workspace.togglePin(id: workspace.activeTabID)
            }
            .shortcut(.pinTab)

            Button("Duplicate Tab") {
                workspace.duplicateTab(id: workspace.activeTabID)
            }
            .shortcut(.duplicateTab)

            Button(workspace.activeTab.isLocked ? "Unlock Tab" : "Lock Tab") {
                workspace.toggleLock(id: workspace.activeTabID)
            }
            .shortcut(.lockTab)

            Button("Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(workspace.activeNavigationState.currentURL.path, forType: .string)
            }
            .shortcut(.copyPath)

            Divider()

            Menu("Tab Groups") {
                Button("Save Tabs as Group...") {
                    let groupName = "Group \(TabGroupService.shared.groups.count + 1)"
                    _ = TabGroupService.shared.saveGroup(name: groupName, tabs: workspace.tabs)
                }
                .shortcut(.saveTabsAsGroup)

                if !TabGroupService.shared.groups.isEmpty {
                    Divider()
                    ForEach(TabGroupService.shared.groups) { group in
                        Button(group.name) {
                            TabGroupService.shared.restore(group: group, into: workspace, replace: false)
                        }
                    }
                }
            }
        }
    }
}
