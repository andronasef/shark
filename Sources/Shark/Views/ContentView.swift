import SwiftUI
import AppKit
import Inject
import StoreKit

public struct ContentView: View {
    @ObserveInjection var inject

    @Bindable var workspaceState: WorkspaceState
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    /// Toolbar widths live in their own object so a resize (or the sidebar animating)
    /// redraws only the Location and Search items, not this whole view and its toolbar.
    @State private var toolbarLayout = ToolbarLayout()
    @State private var isInspectorVisible = false
    @State private var terminalSession = PTYSession()
    @State private var lastHandledTerminalRequestID: UUID?

    @State private var showingNewItemSheet: NewItemType?
    @State private var showingBatchRenameSheet = false

    @State private var isShowingPathPopover = false
    @State private var isShowingGroupPopover = false
    @State private var isShowingActionPopover = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.requestReview) private var requestReview

    public init(workspaceState: WorkspaceState = WorkspaceState()) {
        self.workspaceState = workspaceState
    }

    @ToolbarContentBuilder
    private func finderToolbar(for activeState: NavigationState) -> some CustomizableToolbarContent {
        // AppKit must place these together while the restored window is first measured.
        // Separate navigation items can straddle the sidebar tracking separator at launch.
        ToolbarItem(id: "navigation-location", placement: .navigation) {
            HStack(alignment: .center, spacing: 8) {
                FinderToolbarCaption("Navigation", namesItem: false) {
                    HStack(spacing: 0) {
                        Button { activeState.goBack() } label: {
                            Image(systemName: "chevron.left").frame(width: 27, height: 28)
                                .contentShape(Rectangle())
                        }
                        .disabled(!activeState.canGoBack)
                        .help("Back (⌘[)")
                        .accessibilityLabel("Navigate Back")
                        Divider().frame(height: 14)
                        Button { activeState.goForward() } label: {
                            Image(systemName: "chevron.right").frame(width: 27, height: 28)
                                .contentShape(Rectangle())
                        }
                        .disabled(!activeState.canGoForward)
                        .help("Forward (⌘])")
                        .accessibilityLabel("Navigate Forward")
                        Divider().frame(height: 14)
                        Button { activeState.goUp() } label: {
                            Image(systemName: "chevron.up").frame(width: 27, height: 28)
                                .contentShape(Rectangle())
                        }
                        .disabled(!activeState.canGoUp)
                        .help("Enclosing Folder (⌘↑)")
                        .accessibilityLabel("Navigate Up")
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.88) : Color.primary)
                    .buttonStyle(.plain)
                    .finderGlass()
                    .contextMenu {
                        Button("Enclosing Folder", systemImage: "arrow.up") { activeState.goUp() }
                            .disabled(!activeState.canGoUp)
                    }
                }

                // Left-aligned beside Navigation, using the remaining toolbar width.
                FinderToolbarCaption("Location") {
                    ToolbarWidthReader(layout: toolbarLayout) { layout in
                        Group {
                            if activeState.isBottomPathBarVisible || activeState.isEditingPath {
                                BottomPathBarView(navigationState: activeState, workspace: workspaceState, inToolbar: true)
                            } else {
                                Text(activeState.locationTitle ?? activeState.remoteTitle ?? (activeState.currentURL.lastPathComponent.isEmpty ? "Macintosh HD" : activeState.currentURL.lastPathComponent))
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.95) : Color.primary)
                                    .lineLimit(1)
                                    .frame(height: 28)
                            }
                        }
                        .frame(width: layout.locationWidth)
                    }
                }
            }
        }
        .customizableFinderChromeItem()

        // Keeps the right-hand controls at the trailing edge if the location ends early.
        ToolbarItem(id: "flexible-space", placement: .principal) { Spacer() }
            .customizableFinderChromeItem()

        ToolbarItem(id: "path", placement: .primaryAction) {
            FinderToolbarCaption("Path") {
                Button { isShowingPathPopover.toggle() } label: {
                    FinderToolbarSymbol(symbol: "list.bullet", disclosure: true)
                }
                .buttonStyle(.plain)
                .finderGlass()
                .accessibilityLabel("Path Hierarchy")
                .help("Show Path Hierarchy")
                .popover(isPresented: $isShowingPathPopover, arrowEdge: .bottom) {
                    BreadcrumbPopoverView(navigationState: activeState, workspaceState: workspaceState, isPresented: $isShowingPathPopover)
                }
            }
        }
        .customizableFinderChromeItem()

        ToolbarItem(id: "view-mode", placement: .primaryAction) {
            FinderToolbarCaption("View") {
                HStack(spacing: 0) {
                    viewModeButton(.grid, symbol: "square.grid.2x2", label: "Icons")
                    viewModeButton(.details, symbol: "list.bullet", label: "List")
                    Divider().frame(height: 16)
                    viewModeButton(.compact, symbol: "rectangle.split.3x1", label: "Columns")
                    Divider().frame(height: 16)
                    viewModeButton(.gallery, symbol: "rectangle.bottomthird.inset.filled", label: "Gallery")
                    viewModeButton(.mosaic, symbol: "rectangle.3.group", label: "Mosaic")
                    viewModeButton(.diskUsage, symbol: "chart.pie", label: "Disk Usage")
                }
                .padding(.horizontal, 3)
                .frame(height: 28)
                .finderGlass()
                .accessibilityElement(children: .contain)
                .accessibilityLabel("View Mode")
            }
        }
        .customizableFinderChromeItem()

        ToolbarItem(id: "group-sort", placement: .primaryAction) {
            FinderToolbarCaption("Group") {
                Button { isShowingGroupPopover.toggle() } label: {
                    FinderToolbarSymbol(symbol: "square.grid.3x3", disclosure: true)
                }
                .buttonStyle(.plain)
                .finderGlass()
                .accessibilityLabel("Group and Sort")
                .help("Group & Sort")
                .popover(isPresented: $isShowingGroupPopover, arrowEdge: .bottom) {
                    GroupPopoverView(navigationState: activeState, isPresented: $isShowingGroupPopover)
                }
            }
        }
        .customizableFinderChromeItem()

        ToolbarItem(id: "share", placement: .primaryAction) {
            FinderToolbarCaption("Share") {
                Button { shareCurrentSelection() } label: {
                    FinderToolbarSymbol(symbol: "square.and.arrow.up")
                }
                .buttonStyle(.plain)
                .finderGlass()
                .disabled(!activeState.hasSelection)
                .help("Share Selection")
                .accessibilityLabel("Share Selection")
            }
        }
        .customizableFinderChromeItem()

        utilityToolbar
    }

    @ToolbarContentBuilder
    private var utilityToolbar: some CustomizableToolbarContent {
        ToolbarItem(id: "split", placement: .primaryAction) {
            FinderToolbarCaption("Split") {
                Button { workspaceState.toggleSplit() } label: {
                    FinderToolbarSymbol(symbol: workspaceState.activeTab.isSplit ? "rectangle.split.2x1.fill" : "rectangle.split.2x1")
                }
                .buttonStyle(.plain)
                .finderGlass(isSelected: workspaceState.activeTab.isSplit)
                .help("Toggle Split View (F3)")
                .accessibilityLabel("Toggle Split View")
                .accessibilityValue(workspaceState.activeTab.isSplit ? "On" : "Off")
            }
        }
        .customizableFinderChromeItem()

        ToolbarItem(id: "terminal", placement: .primaryAction) {
            FinderToolbarCaption("Terminal") {
                Button { toggleTerminalDrawer() } label: {
                    FinderToolbarSymbol(symbol: workspaceState.isTerminalVisible ? "terminal.fill" : "terminal")
                }
                .buttonStyle(.plain)
                .finderGlass(isSelected: workspaceState.isTerminalVisible)
                .help("Toggle Terminal (F4)")
                .accessibilityLabel("Toggle Terminal")
                .accessibilityValue(workspaceState.isTerminalVisible ? "On" : "Off")
            }
        }
        .customizableFinderChromeItem()

        ToolbarItem(id: "actions", placement: .primaryAction) {
            FinderToolbarCaption("Action") {
                Button { isShowingActionPopover.toggle() } label: {
                    FinderToolbarSymbol(symbol: "ellipsis")
                }
                .buttonStyle(.plain)
                .finderGlass()
                .help("Action Menu")
                .accessibilityLabel("Action Menu")
                .popover(isPresented: $isShowingActionPopover, arrowEdge: .bottom) {
                    ActionPopoverView(
                        activeState: activeState,
                        isPresented: $isShowingActionPopover,
                        onNewFolder: { showingNewItemSheet = .folder },
                        onNewFile: { showingNewItemSheet = .file },
                        onGetInfo: { isInspectorVisible.toggle() },
                        onDuplicate: { duplicateSelected() },
                        onRename: {
                            if activeState.selectedItemIDs.count > 1 { showingBatchRenameSheet = true }
                        },
                        onTrash: { trashSelectedItems() },
                        onToggleSplit: { workspaceState.toggleSplit() },
                        onToggleTerminal: { toggleTerminalDrawer() }
                    )
                }
            }
        }
        .customizableFinderChromeItem()

        ToolbarItem(id: "search", placement: .primaryAction) {
            FinderToolbarCaption("Search") {
                ToolbarWidthReader(layout: toolbarLayout) { layout in
                    FinderSearchField(text: Bindable(activeState).filterText, scope: Bindable(activeState).searchScope,
                                      nameOnly: Bindable(activeState).searchNameOnly, focusRequest: workspaceState.searchFocusRequest,
                                      width: ToolbarConfiguration.searchWidth(availableWidth: layout.detailWidth),
                                      wideScopes: !activeState.isRemote,
                                      onExit: { activeState.endSearch() })
                }
            }
        }
        .customizableFinderChromeItem()
    }

    private func viewModeButton(_ mode: ViewMode, symbol: String, label: String) -> some View {
        Button { activeState.viewMode = mode } label: {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.9) : Color.primary)
                .frame(width: 27, height: 24)
                .background {
                    if activeState.viewMode == mode {
                        Capsule().fill(colorScheme == .dark ? Color.white.opacity(0.2) : Color.primary.opacity(0.15))
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label + " View")
        .accessibilityAddTraits(activeState.viewMode == mode ? .isSelected : [])
    }

    private var activeState: NavigationState {
        workspaceState.activeNavigationState
    }

    /// Nil in Recents, a tag or a Smart Folder with nothing selected: there is no folder to describe.
    private var inspectorTargetURL: URL? {
        if let anchor = activeState.selectionAnchorID, activeState.selectedItemIDs.contains(anchor) {
            return anchor
        }
        if let firstSelected = activeState.selectedItems.first {
            return firstSelected.url
        }
        return activeState.locationTitle == nil ? activeState.currentURL : nil
    }

    private var terminalVisibleBinding: Binding<Bool> {
        Binding(
            get: { workspaceState.isTerminalVisible },
            set: { workspaceState.isTerminalVisible = $0 }
        )
    }

    public var body: some View {
        // Read the active navigation in the parent body so a tab selected by an external
        // open event updates the toolbar as well as the tab strip and directory content.
        let activeState = workspaceState.activeNavigationState
        return NavigationSplitView(columnVisibility: $columnVisibility) {
            PlacesSidebarView(navigationState: activeState)
                .navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 280)
        } detail: {
            VStack(spacing: 0) {
                // Pro Tab Strip (QTTabBar / Finder look)
                TabStripView(workspace: workspaceState)
                    // Here, not in the sidebar, so it also works while the sidebar is hidden.
                    .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { note in
                        if let volume = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL { workspaceState.leaveVolume(volume) }
                    }

                // Middle Area: Dual Pane + optional Right Inspector
                HStack(spacing: 0) {
                    DualPaneContainerView(tab: workspaceState.activeTab)
                        .id(workspaceState.activeTabID)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if isInspectorVisible {
                        Divider()
                        if let target = inspectorTargetURL {
                            InspectorPanelView(
                                targetURL: target,
                                isPresented: $isInspectorVisible,
                                navigationState: activeState
                            )
                        } else {
                            InspectorPlaceholderView(title: activeState.locationTitle ?? "", isPresented: $isInspectorVisible)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Bottom Embedded Terminal Drawer (F4)
                if workspaceState.isTerminalVisible {
                    TerminalDrawerContainerView(
                        session: terminalSession,
                        isPresented: terminalVisibleBinding,
                        currentDirectory: activeState.currentURL
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbar(id: ToolbarConfiguration.identifier) { finderToolbar(for: activeState) }
            .toolbarBackground(ThemeStore.shared.theme?.chromeColor ?? .clear, for: .windowToolbar)
            .toolbarBackground(ThemeStore.shared.theme == nil ? .automatic : .visible, for: .windowToolbar)
            .background(ToolbarLayoutObserver(layout: toolbarLayout))
        }
        .environment(workspaceState)
        .themedWindow()
        .background(FileServicesInstaller(selection: { workspaceState.activeNavigationState.selectedItems.map(\.url) }))
        .onChange(of: workspaceState.isTerminalVisible) { _, visible in
            TelemetryService.shared.logTerminalToggled(isVisible: visible)
            if visible {
                if !terminalSession.hasStarted, let request = workspaceState.embeddedTerminalRequest {
                    lastHandledTerminalRequestID = request.id
                }
                prepareTerminal(for: workspaceState.embeddedTerminalRequest, fallback: activeState.currentURL)
                terminalSession.start()
                DispatchQueue.main.async { terminalSession.focus() }
            } else {
                TerminalKeyboardOwnership.shared.clear(in: terminalSession.terminalView?.window)
                terminalSession.terminalView?.window?.makeFirstResponder(nil)
                workspaceState.embeddedTerminalRequest = nil
            }
        }
        .onChange(of: activeState.viewMode) { _, newMode in
            TelemetryService.shared.logViewModeChanged(mode: newMode.rawValue)
        }
        .onChange(of: workspaceState.embeddedTerminalRequest) { _, request in
            if let request, request.id != lastHandledTerminalRequestID {
                if !terminalSession.hasStarted {
                    prepareTerminal(for: request, fallback: request.directory)
                } else if let command = request.sshArguments.map(PTYSession.sshCommandLine) ?? (try? terminalSession.useDirectory(request.directory)) {
                    // Never touch the shell's input or the clipboard without asking.
                    let isRemote = request.sshArguments != nil
                    let alert = NSAlert()
                    alert.messageText = L10n.text("The terminal is already running")
                    alert.informativeText = isRemote
                        ? L10n.text("Copy an ssh command for this folder to paste when you are ready? Your current input and running commands stay as they are.")
                        : L10n.text("Copy a cd command for this folder to paste when you are ready? Your current input and running commands stay as they are.")
                    alert.addButton(withTitle: L10n.text(isRemote ? "Copy ssh Command" : "Copy cd Command"))
                    alert.addButton(withTitle: L10n.text("Cancel"))
                    if alert.runModal() == .alertFirstButtonReturn {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                    }
                }
                lastHandledTerminalRequestID = request.id
                DispatchQueue.main.async { terminalSession.focus() }
            }
        }
        .sheet(item: Binding(
            get: { showingNewItemSheet ?? activeState.requestedNewItemType },
            set: {
                showingNewItemSheet = $0
                activeState.requestedNewItemType = $0
            }
        )) { itemType in
            NewItemSheet(
                type: itemType,
                parentURL: activeState.currentURL,
                navigationState: activeState,
                onCreated: {
                    Task { await activeState.reloadCurrentDirectory() }
                }
            )
        }
        .overlay {
            if workspaceState.isCommandPalettePresented {
                CommandPaletteView(workspace: workspaceState)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            // Only the share card is custom. Ratings go through the system review sheet below (guideline 5.6.1).
            if let prompt = EngagementPromptService.shared.activePrompt, prompt == .shareWithFriends {
                EngagementPromptCard(
                    prompt: prompt,
                    onPrimaryAction: {
                        EngagementPromptService.shared.shareShark()
                    },
                    onSnooze: {
                        EngagementPromptService.shared.snooze(prompt: prompt)
                    },
                    onDismiss: {
                        EngagementPromptService.shared.dismissPermanently(prompt: prompt)
                    }
                )
                .padding(.trailing, 20)
                .padding(.bottom, 24)
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .opacity.combined(with: .scale(scale: 0.95))
                ))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: EngagementPromptService.shared.activePrompt)
        .onChange(of: EngagementPromptService.shared.activePrompt) { _, prompt in
            guard prompt == .rateAppStore else { return }
            // The system decides whether to show its own sheet; the prompt is spent either way.
            requestReview()
            EngagementPromptService.shared.snooze(prompt: .rateAppStore)
        }
        #if Sparkle
        .modifier(AskpassSheetModifier())
        #endif
        .sheet(isPresented: $showingBatchRenameSheet) {
            let selectedItems = activeState.selectedItems
            BatchRenameSheet(
                items: selectedItems,
                onRenameComplete: {
                    Task { await activeState.refreshAfterMutation() }
                }
            )
        }
        .background {
            Group {
                Button(String()) { triggerQuickLook() }.keyboardShortcut(.space, modifiers: [])
                Button(String()) {
                    if activeState.selectedItemIDs.count > 1 { showingBatchRenameSheet = true }
                }.keyboardShortcut("r", modifiers: [.command, .shift])
                Button(String()) { workspaceState.toggleSplit() }.keyboardShortcut("s", modifiers: [.command, .shift])
                Button(String()) { workspaceState.previousTab() }.keyboardShortcut("[", modifiers: [.command, .shift])
                Button(String()) { workspaceState.nextTab() }.keyboardShortcut("]", modifiers: [.command, .shift])
                Button(String()) { isInspectorVisible.toggle() }.keyboardShortcut("i", modifiers: [.command, .option])
                Button(String()) { workspaceState.toggleCommandPalette() }.keyboardShortcut("p", modifiers: [.command, .shift])
                // F4 often launches Launchpad or Spotlight, so the drawer also has ⌃`.
                Button(String()) { toggleTerminalDrawer() }.keyboardShortcut("`", modifiers: .control)
                Button(String()) { activeState.goBack() }.keyboardShortcut("[", modifiers: .command)
                Button(String()) { activeState.goForward() }.keyboardShortcut("]", modifiers: .command)
                Button(String()) { isInspectorVisible.toggle() }.keyboardShortcut(KeyEquivalent(Character(UnicodeScalar(NSF11FunctionKey)!)), modifiers: [])
            }
            .opacity(0)
            .allowsHitTesting(false)
        }
        .enableInjection()
    }

    /// Points a terminal that has not started at its request: an ssh session for a server folder, else a local
    /// folder. The drawer is a local tool, so a remote pane with no request gets a shell in the home folder;
    /// Open in Terminal is how to get a server shell.
    private func prepareTerminal(for request: EmbeddedTerminalRequest?, fallback: URL) {
        if let request, let arguments = request.sshArguments {
            terminalSession.prepareRemoteSession(arguments: arguments, label: request.remoteLabel ?? request.directory.path)
        } else {
            terminalSession.prepareInitialDirectory(request?.directory ?? (fallback.isFileURL ? fallback : FileManager.default.homeDirectoryForCurrentUser))
        }
    }

    private func toggleTerminalDrawer() {
        workspaceState.isTerminalVisible.toggle()
    }

    private func triggerQuickLook() {
        let urls = activeState.selectedItems.map(\.url)
        guard !urls.isEmpty else { return }
        QuickLookCoordinator.shared.toggleQuickLook(for: urls)
    }

    private func trashSelectedItems() {
        Task {
            if activeState.isRemote { await activeState.deleteSelectedPermanently() } else { await activeState.trashSelected() }
        }
    }

    private func duplicateSelected() {
        Task { await activeState.duplicateSelected() }
    }

    private func shareCurrentSelection() {
        let urls = activeState.selectedItems.map(\.url)
        guard !urls.isEmpty else { return }
        let picker = NSSharingServicePicker(items: urls)
        if let window = NSApp.keyWindow {
            picker.show(relativeTo: .zero, of: window.contentView ?? NSView(), preferredEdge: .minY)
        }
    }
}

// MARK: - Breadcrumb Popover
private struct BreadcrumbPopoverView: View {
    @Bindable var navigationState: NavigationState
    let workspaceState: WorkspaceState
    @Binding var isPresented: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Path Hierarchy")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 4)

            Divider()

            let segments = getSegments()
            ForEach(segments, id: \.self) { url in
                let isCurrent = (url.standardizedFileURL.path == navigationState.currentURL.standardizedFileURL.path)
                Button(action: {
                    let isCmd = NSEvent.modifierFlags.contains(.command)
                    workspaceState.open(url, from: navigationState, newTab: isCmd)
                    isPresented = false
                }) {
                    HStack(spacing: 8) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                            .resizable()
                            .frame(width: 16, height: 16)
                        Text(url.lastPathComponent.isEmpty ? "Macintosh HD" : url.lastPathComponent)
                            .font(.system(size: 12, weight: isCurrent ? .bold : .regular))
                            .foregroundColor(isCurrent ? ThemeStore.shared.accent : .primary)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onMiddleClick {
                    workspaceState.open(url, from: navigationState, newTab: true)
                    isPresented = false
                }
            }
        }
        .padding(.bottom, 6)
        .frame(minWidth: 220)
    }

    private func getSegments() -> [URL] {
        var res: [URL] = []
        var cur = navigationState.currentURL.standardizedFileURL
        while true {
            res.insert(cur, at: 0)
            if cur.path == "/" { break }
            let parent = cur.deletingLastPathComponent()
            if parent.path == cur.path { break }
            cur = parent
        }
        return res
    }
}

// MARK: - Group Popover
private struct GroupPopoverView: View {
    @Bindable var navigationState: NavigationState
    @Binding var isPresented: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Sort By")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 4)

            Divider()

            ForEach(SortField.allCases) { field in
                let isSelected = (navigationState.sortField == field)
                Button(action: {
                    navigationState.sortField = field
                    isPresented = false
                }) {
                    HStack {
                        Text(field.rawValue)
                            .font(.system(size: 12))
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(ThemeStore.shared.accent)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Divider()

            Text(L10n.text("Group By"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)
                .padding(.horizontal, 10)
                .padding(.top, 4)

            ForEach(GroupField.allCases) { field in
                Button(action: {
                    navigationState.groupField = field
                    isPresented = false
                }) {
                    HStack {
                        Text(L10n.text(field.rawValue)).font(.system(size: 12))
                        Spacer()
                        if navigationState.groupField == field {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(ThemeStore.shared.accent)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Divider()

            Button(action: {
                navigationState.sortAscending.toggle()
                isPresented = false
            }) {
                HStack {
                    Text(navigationState.sortAscending ? "Descending" : "Ascending")
                        .font(.system(size: 12))
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 6)
        .frame(minWidth: 160)
    }
}

// MARK: - Action Popover
private struct ActionPopoverView: View {
    let activeState: NavigationState
    @Binding var isPresented: Bool
    let onNewFolder: () -> Void
    let onNewFile: () -> Void
    let onGetInfo: () -> Void
    let onDuplicate: () -> Void
    let onRename: () -> Void
    let onTrash: () -> Void
    let onToggleSplit: () -> Void
    let onToggleTerminal: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            popoverItem("New Folder", icon: "folder.badge.plus") {
                isPresented = false
                onNewFolder()
            }
            // A server has no New File or Duplicate; the menus leave them out too.
            if !activeState.isRemote {
                popoverItem("New File", icon: "doc.badge.plus") {
                    isPresented = false
                    onNewFile()
                }
            }
            Divider()
            popoverItem("Get Info (⌘I)", icon: "info.circle") {
                isPresented = false
                onGetInfo()
            }
            if !activeState.isRemote {
                popoverItem("Duplicate (⌘D)", icon: "plus.square.on.square") {
                    isPresented = false
                    onDuplicate()
                }
            }
            popoverItem("Rename...", icon: "pencil") {
                isPresented = false
                onRename()
            }
            Divider()
            popoverItem("Move to Trash (⌘⌫)", icon: "trash", isDestructive: true) {
                isPresented = false
                onTrash()
            }
            Divider()
            popoverItem("Enclosing Folder", icon: "arrow.up") {
                isPresented = false
                activeState.goUp()
            }
            popoverItem("Toggle Split View (F3)", icon: "rectangle.split.2x1", action: {
                isPresented = false
                onToggleSplit()
            })
            popoverItem("Toggle Terminal (F4)", icon: "terminal", action: {
                isPresented = false
                onToggleTerminal()
            })
            Divider()
            popoverItem("Show Hidden Files (⇧⌘.)", icon: activeState.showHiddenFiles ? "eye.slash" : "eye") {
                activeState.showHiddenFiles.toggle()
                isPresented = false
            }
        }
        .padding(6)
        .frame(minWidth: 190)
    }

    private func popoverItem(_ title: String, icon: String, isDestructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundColor(isDestructive ? .red : .primary)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 12))
                    .foregroundColor(isDestructive ? .red : .primary)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
