import Foundation
import Observation

public enum TabPlacement: Sendable {
    case end
    case afterActive
}

public struct EmbeddedTerminalRequest: Identifiable, Equatable {
    public let id = UUID()
    public let directory: URL
    /// Set for a server folder: the ssh argv the embedded terminal runs instead of a local shell.
    public var sshArguments: [String]? = nil
    /// What "Started in" shows for a server folder.
    public var remoteLabel: String? = nil
}

@Observable
@MainActor
public final class WorkspaceState {
    public var tabs: [WorkspaceTab] = []
    public var activeTabID: UUID
    public var closedTabs: [ClosedTab] = []
    public var isTerminalVisible: Bool = false
    public var sidebarHasKeyboardFocus: Bool = false
    public var embeddedTerminalRequest: EmbeddedTerminalRequest?
    public var isCommandPalettePresented: Bool = false

    /// Incremented by Edit › Find; the toolbar search field takes focus when it changes.
    public var searchFocusRequest = 0

    public func openEmbeddedTerminal(at url: URL, from source: NavigationState) throws {
        let directory = try TerminalOpener.directory(for: url)
        if let owner = tabs.first(where: { $0.contains(source) }) {
            activeTabID = owner.id
            owner.activeNavigationState = source
        }
        embeddedTerminalRequest = EmbeddedTerminalRequest(directory: directory)
        isTerminalVisible = true
    }

    #if Sparkle
    /// Open in Terminal on a server folder. Connects first, so any prompt goes through the sign-in sheets
    /// and never into the terminal; a file opens its parent folder.
    func openRemoteTerminal(at url: URL, isFolder: Bool = true, from source: NavigationState) async throws {
        guard var location = SFTPLocation(url: url) else { throw CocoaError(.fileReadUnsupportedScheme) }
        if !isFolder, let parent = location.parent { location = parent }
        try await SFTPConnections.shared.ensureConnected(location.server)
        let arguments = try await SFTPService.shared.terminalArguments(for: location)
        if let owner = tabs.first(where: { $0.contains(source) }) {
            activeTabID = owner.id
            owner.activeNavigationState = source
        }
        embeddedTerminalRequest = EmbeddedTerminalRequest(directory: location.url, sshArguments: arguments,
                                                          remoteLabel: location.displayPath)
        isTerminalVisible = true
    }
    #endif

    public init(initialURL: URL? = nil) {
        let firstTab = WorkspaceTab(initialURL: initialURL)
        self.tabs = [firstTab]
        self.activeTabID = firstTab.id
        self.closedTabs = []
    }

    public init(snapshot: WorkspaceSnapshot) {
        var restoredTabs: [WorkspaceTab] = []
        for tabSnap in snapshot.tabs {
            let tab = WorkspaceState.buildTab(from: tabSnap)
            restoredTabs.append(tab)
        }

        // Ensure non-empty invariant
        if restoredTabs.isEmpty {
            let fallback = WorkspaceTab(initialURL: FileManager.default.homeDirectoryForCurrentUser)
            restoredTabs = [fallback]
        }

        // Enforce pinned-prefix invariant with stable partition
        let pinned = restoredTabs.filter { $0.isPinned }
        let unpinned = restoredTabs.filter { !$0.isPinned }
        let finalTabs = pinned + unpinned

        let chosenID: UUID
        if let targetID = snapshot.activeTabID, finalTabs.contains(where: { $0.id == targetID }) {
            chosenID = targetID
        } else {
            chosenID = finalTabs.first!.id
        }

        self.tabs = finalTabs
        self.activeTabID = chosenID
        // Cap closed tabs at 20
        self.closedTabs = Array(snapshot.closedTabs.prefix(20))
    }

    public var pinnedCount: Int {
        tabs.filter { $0.isPinned }.count
    }

    public var unpinnedTabs: [WorkspaceTab] {
        tabs.filter { !$0.isPinned }
    }

    public var pinnedTabs: [WorkspaceTab] {
        tabs.filter { $0.isPinned }
    }

    public var activeTab: WorkspaceTab {
        if let found = tabs.first(where: { $0.id == activeTabID }) {
            return found
        }
        return tabs.first!
    }

    public var activeNavigationState: NavigationState {
        activeTab.activeNavigationState
    }

    /// Open events preserve existing tabs and return unsupported/missing URLs for a user-facing error.
    @discardableResult
    func openExternalFolders(_ urls: [URL]) -> [URL] {
        var rejected: [URL] = []
        for url in urls {
            guard url.isFileURL,
                  let values = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
                  values.isDirectory == true, values.isPackage != true else {
                rejected.append(url)
                continue
            }
            let target = url.standardizedFileURL
            let canonical = target.resolvingSymlinksInPath()
            let showing = { (pane: NavigationState) in
                pane.currentURL.standardizedFileURL.resolvingSymlinksInPath() == canonical
            }
            if let tab = tabs.first(where: { $0.panes.contains(where: showing) }),
               let pane = tab.panes.first(where: showing) {
                activeTabID = tab.id
                tab.activeNavigationState = pane
            } else {
                newTab(url: target)
            }
        }
        return rejected
    }

    #if Sparkle
    /// Opens a server folder in a new selected tab, or in the active pane when the tab is split. No path means
    /// the user's home folder on the server.
    func openServer(_ server: SFTPServer, path: String?) {
        let url = SFTPLocation(server: server, path: path ?? "").url
        if activeTab.isSplit {
            open(url, from: activeNavigationState, newTab: false)
        } else {
            newTab(url: url)
        }
    }
    #endif

    /// Every pane showing a disk that was just unmounted, here, in Finder or by unplugging it, moves off it.
    func leaveVolume(_ volume: URL) {
        for tab in tabs {
            // The hidden second pane too: F3 would bring the missing disk back.
            for pane in tab.panes + (tab.isSplit ? [] : [tab.secondaryPane]) { pane.leaveVolume(volume) }
        }
    }

    /// Opens each item's folder and selects the item, like Finder's Reveal. Returns URLs that do not exist.
    @discardableResult
    func reveal(_ urls: [URL]) -> [URL] {
        var rejected: [URL] = []
        for url in urls {
            guard url.isFileURL, FileManager.default.fileExists(atPath: url.path) else {
                rejected.append(url)
                continue
            }
            openExternalFolders([url.deletingLastPathComponent()])
            activeNavigationState.reveal(url)
        }
        return rejected
    }

    public func newTab(
        url: URL? = nil,
        placement: TabPlacement = .end,
        select: Bool = true
    ) {
        let targetURL = url ?? activeNavigationState.currentURL
        let tab = WorkspaceTab(initialURL: targetURL)
        EngagementPromptService.shared.recordInteraction()

        let insertIndex: Int
        switch placement {
        case .end:
            insertIndex = tabs.count
        case .afterActive:
            if let activeIndex = tabs.firstIndex(where: { $0.id == activeTabID }) {
                insertIndex = activeIndex + 1
            } else {
                insertIndex = tabs.count
            }
        }

        let clamped = max(pinnedCount, insertIndex)
        tabs.insert(tab, at: min(clamped, tabs.count))
        if select {
            activeTabID = tab.id
        }
        TelemetryService.shared.logTabOpened(totalTabs: tabs.count)
    }

    public func togglePin(id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        let tab = tabs[index]
        tab.isPinned.toggle()
        tabs.remove(at: index)

        if tab.isPinned {
            let dest = pinnedCount
            tabs.insert(tab, at: dest)
        } else {
            let dest = pinnedCount
            tabs.insert(tab, at: dest)
        }
    }

    public func toggleLock(id: UUID) {
        guard let tab = tabs.first(where: { $0.id == id }) else { return }
        tab.isLocked.toggle()
    }

    public func setColor(_ color: TabColor?, for id: UUID) {
        guard let tab = tabs.first(where: { $0.id == id }) else { return }
        tab.color = color
    }

    public func duplicateTab(id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        let source = tabs[index]

        var snap = snapshotForTab(source)
        snap.id = UUID()
        snap.isLocked = false
        let copy = Self.buildTab(from: snap)

        let destIndex = index + 1
        let clamped = source.isPinned ? min(destIndex, pinnedCount) : max(pinnedCount, destIndex)
        tabs.insert(copy, at: min(clamped, tabs.count))
        activeTabID = copy.id
    }

    /// Locked tabs stay open, matching Close Other Tabs and Close Tabs to the Right.
    public func closeTab(id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }), !tabs[index].isLocked else { return }
        let tabToClose = tabs[index]

        let snap = snapshotForTab(tabToClose)
        closedTabs.insert(ClosedTab(tab: snap, index: index), at: 0)
        if closedTabs.count > 20 {
            closedTabs.removeLast()
        }

        let closingActive = (id == activeTabID)

        if tabs.count == 1 {
            let homeTab = WorkspaceTab(initialURL: FileManager.default.homeDirectoryForCurrentUser)
            tabs = [homeTab]
            activeTabID = homeTab.id
            TelemetryService.shared.logTabClosed(totalTabs: tabs.count)
            return
        }

        tabs.remove(at: index)

        if closingActive {
            let nextIndex = min(index, tabs.count - 1)
            activeTabID = tabs[nextIndex].id
        }
        TelemetryService.shared.logTabClosed(totalTabs: tabs.count)
    }

    public func closeOtherTabs(id: UUID) {
        guard tabs.contains(where: { $0.id == id }) else { return }

        var remaining: [WorkspaceTab] = []
        for (idx, tab) in tabs.enumerated() {
            if tab.id == id || tab.isPinned || tab.isLocked {
                remaining.append(tab)
            } else {
                let snap = snapshotForTab(tab)
                closedTabs.insert(ClosedTab(tab: snap, index: idx), at: 0)
            }
        }
        if closedTabs.count > 20 {
            closedTabs = Array(closedTabs.prefix(20))
        }

        tabs = remaining
        activeTabID = id
    }

    public func closeTabsToRight(id: UUID) {
        guard let targetIndex = tabs.firstIndex(where: { $0.id == id }) else { return }

        var remaining: [WorkspaceTab] = []
        for (idx, tab) in tabs.enumerated() {
            if idx <= targetIndex || tab.isPinned || tab.isLocked {
                remaining.append(tab)
            } else {
                let snap = snapshotForTab(tab)
                closedTabs.insert(ClosedTab(tab: snap, index: idx), at: 0)
            }
        }
        if closedTabs.count > 20 {
            closedTabs = Array(closedTabs.prefix(20))
        }

        tabs = remaining
        if !tabs.contains(where: { $0.id == activeTabID }) {
            activeTabID = id
        }
    }

    public func reopenClosedTab(at closedIndex: Int = 0) {
        guard !closedTabs.isEmpty, closedIndex < closedTabs.count else { return }
        let closed = closedTabs.remove(at: closedIndex)
        let tab = WorkspaceState.buildTab(from: closed.tab)

        let targetIndex = min(closed.index, tabs.count)
        let clamped: Int
        if tab.isPinned {
            clamped = min(targetIndex, pinnedCount)
        } else {
            clamped = max(pinnedCount, min(targetIndex, tabs.count))
        }

        tabs.insert(tab, at: clamped)
        activeTabID = tab.id
    }

    public func selectTab(id: UUID) {
        if tabs.contains(where: { $0.id == id }) {
            activeTabID = id
        }
    }

    public func selectTab(number: Int) {
        if number >= 1 && number <= 8 {
            let index = number - 1
            if index < tabs.count {
                activeTabID = tabs[index].id
            }
        } else if number == 9 {
            if let last = tabs.last {
                activeTabID = last.id
            }
        }
    }

    /// Final index for moving the tab at `currIndex` into insertion slot `slot` (the gap before the
    /// element now at that index, 0...tabs.count, like `Array.move(fromOffsets:toOffset:)`),
    /// clamped to the tab's pinned or unpinned group.
    private func clampedFinalIndex(of tab: WorkspaceTab, at currIndex: Int, slot: Int) -> Int {
        let dest = slot > currIndex ? slot - 1 : slot
        if tab.isPinned {
            return max(0, min(dest, max(0, pinnedCount - 1)))
        }
        return max(pinnedCount, min(dest, max(pinnedCount, tabs.count - 1)))
    }

    /// Moves a tab into insertion slot `destinationIndex` (the gap before the tab currently at that index).
    public func moveTab(id: UUID, to destinationIndex: Int) {
        guard let currIndex = tabs.firstIndex(where: { $0.id == id }) else { return }
        let tab = tabs[currIndex]
        let finalIndex = clampedFinalIndex(of: tab, at: currIndex, slot: destinationIndex)
        if currIndex == finalIndex { return }
        tabs.remove(at: currIndex)
        tabs.insert(tab, at: finalIndex)
    }

    /// Moves a tab `offset` places (+1 right, -1 left) within its pinned or unpinned group.
    public func moveTab(id: UUID, by offset: Int) {
        guard let currIndex = tabs.firstIndex(where: { $0.id == id }) else { return }
        moveTab(id: id, to: offset > 0 ? currIndex + offset + 1 : currIndex + offset)
    }

    public func canMoveTab(id: UUID, by offset: Int) -> Bool {
        guard let currIndex = tabs.firstIndex(where: { $0.id == id }) else { return false }
        let slot = offset > 0 ? currIndex + offset + 1 : currIndex + offset
        return clampedFinalIndex(of: tabs[currIndex], at: currIndex, slot: slot) != currIndex
    }

    public func open(_ url: URL, from pane: NavigationState, newTab: Bool) {
        guard let owner = tabs.first(where: { $0.contains(pane) }) else {
            pane.navigateTo(url)
            return
        }

        if newTab {
            let ownerIndex = tabs.firstIndex(where: { $0.id == owner.id }) ?? (tabs.count - 1)
            let newTabItem = WorkspaceTab(initialURL: url)
            let destIndex = max(pinnedCount, ownerIndex + 1)
            tabs.insert(newTabItem, at: min(destIndex, tabs.count))
            // Selection unchanged for background tab
        } else if owner.isLocked {
            let ownerIndex = tabs.firstIndex(where: { $0.id == owner.id }) ?? (tabs.count - 1)
            let newTabItem = WorkspaceTab(initialURL: url)
            let destIndex = max(pinnedCount, ownerIndex + 1)
            tabs.insert(newTabItem, at: min(destIndex, tabs.count))
            activeTabID = newTabItem.id
        } else {
            pane.navigateTo(url)
        }
    }

    public func nextTab() {
        guard tabs.count > 1, let index = tabs.firstIndex(where: { $0.id == activeTabID }) else { return }
        let nextIndex = (index + 1) % tabs.count
        activeTabID = tabs[nextIndex].id
    }

    public func previousTab() {
        guard tabs.count > 1, let index = tabs.firstIndex(where: { $0.id == activeTabID }) else { return }
        let prevIndex = (index - 1 + tabs.count) % tabs.count
        activeTabID = tabs[prevIndex].id
    }

    public func toggleSplit() {
        activeTab.toggleSplit()
        TelemetryService.shared.logSplitViewToggled(isSplit: activeTab.isSplit)
    }

    public func toggleActivePane() {
        activeTab.toggleActivePane()
    }

    public func splitActivePane(_ axis: SplitAxis) {
        activeTab.split(axis: axis)
    }

    public func closeActivePane() {
        activeTab.close()
    }

    public func toggleCommandPalette() {
        isCommandPalettePresented.toggle()
    }

    public func snapshot() -> WorkspaceSnapshot {
        let tabSnaps = tabs.map { snapshotForTab($0) }
        return WorkspaceSnapshot(tabs: tabSnaps, activeTabID: activeTabID, closedTabs: closedTabs)
    }

    private func snapshotForTab(_ tab: WorkspaceTab) -> TabSnapshot {
        // No per-pane bookmarks: access comes from the folders the user granted, which the bookmark
        // manager resolves for any path beneath them. Creating one per autosave grew bookmarks.json
        // without bound and slowed launch.
        let panes = tab.panes
        return TabSnapshot(
            id: tab.id,
            isPinned: tab.isPinned,
            isLocked: tab.isLocked,
            color: tab.color,
            isSplit: tab.isSplit,
            activePane: tab.activePane,
            primary: PaneSnapshot(tab.primaryPane),
            secondary: PaneSnapshot(tab.secondaryPane),
            panes: panes.count > 2 ? panes.map(PaneSnapshot.init) : nil,
            layout: tab.isSplit ? tab.layout.shape : nil,
            activeIndex: panes.firstIndex { $0 === tab.activeNavigationState }
        )
    }

    private static func buildTab(from snap: TabSnapshot) -> WorkspaceTab {
        if let data = snap.primary.bookmarkData {
            _ = SecurityScopedBookmarkManager.shared.resolveBookmark(data: data)
        }
        if let data = snap.secondary.bookmarkData {
            _ = SecurityScopedBookmarkManager.shared.resolveBookmark(data: data)
        }

        let validPrimaryURL = existingAncestor(snap.primary.url)
        let validSecondaryURL = existingAncestor(snap.secondary.url)

        let tab = WorkspaceTab(
            id: snap.id,
            initialURL: validPrimaryURL,
            isPinned: snap.isPinned,
            isLocked: snap.isLocked,
            color: snap.color
        )
        snap.primary.apply(to: tab.primaryPane, navigate: false)
        tab.secondaryPane.navigateTo(validSecondaryURL)
        snap.secondary.apply(to: tab.secondaryPane, navigate: false)

        // Three or more panes, or a split other than one row of two: the saved tree. Older sessions have none.
        let saved = snap.panes ?? (snap.isSplit ? [snap.primary, snap.secondary] : [])
        if let shape = snap.layout, saved.count > 1 {
            let extra = saved.dropFirst(2).map { saved -> NavigationState in
                let pane = NavigationState(initialURL: existingAncestor(saved.url))
                saved.apply(to: pane, navigate: false)
                return pane
            }
            let panes = [tab.primaryPane, tab.secondaryPane] + extra
            if !tab.restore(shape, panes: panes, activeIndex: snap.activeIndex ?? 0) {
                tab.isSplit = snap.isSplit
                tab.activePane = snap.activePane
            }
        } else {
            tab.isSplit = snap.isSplit
            tab.activePane = snap.activePane
        }

        return tab
    }
}
