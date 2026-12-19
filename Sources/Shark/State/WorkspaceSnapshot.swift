import Foundation

public func existingAncestor(_ url: URL) -> URL {
    #if Sparkle
    // A server folder is not on this disk. Restoring keeps it as is and connects when the tab is shown.
    if url.scheme == "sftp" { return url }
    #endif
    var u = url.standardizedFileURL
    var isDir: ObjCBool = false
    while u.path != "/" {
        if FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue {
            return u
        }
        u.deleteLastPathComponent()
    }
    return FileManager.default.homeDirectoryForCurrentUser
}

public struct PaneSnapshot: Codable, Equatable, Sendable {
    public var url: URL
    public var viewMode: String
    public var sortField: String
    public var sortAscending: Bool
    public var showHidden: Bool
    public var iconSize: CGFloat
    public var bookmarkData: Data?

    public init(
        url: URL,
        viewMode: String,
        sortField: String,
        sortAscending: Bool,
        showHidden: Bool,
        iconSize: CGFloat,
        bookmarkData: Data? = nil
    ) {
        self.url = url
        self.viewMode = viewMode
        self.sortField = sortField
        self.sortAscending = sortAscending
        self.showHidden = showHidden
        self.iconSize = iconSize
        self.bookmarkData = bookmarkData
    }

    public var decodedViewMode: ViewMode {
        ViewMode.allCases.first { "\($0)" == viewMode } ?? DefaultViewModeSetting.preferredViewMode()
    }

    public var decodedSortField: SortField {
        SortField.allCases.first { "\($0)" == sortField } ?? .name
    }
}

@MainActor
extension PaneSnapshot {
    init(_ pane: NavigationState) {
        self.init(url: pane.currentURL, viewMode: String(describing: pane.viewMode),
                  sortField: String(describing: pane.sortField), sortAscending: pane.sortAscending,
                  showHidden: pane.showHiddenFiles, iconSize: pane.iconSize)
    }

    /// Puts the saved view settings on `pane` without remembering them for its folder.
    func apply(to pane: NavigationState, navigate: Bool) {
        if navigate { pane.navigateTo(existingAncestor(url)) }
        pane.withoutRemembering {
            pane.viewMode = decodedViewMode
            pane.sortField = decodedSortField
            pane.sortAscending = sortAscending
            pane.showHiddenFiles = showHidden
            pane.iconSize = iconSize
        }
    }
}

public struct TabSnapshot: Codable, Equatable, Sendable {
    public var id: UUID
    public var isPinned: Bool
    public var isLocked: Bool
    public var color: TabColor?
    public var isSplit: Bool
    public var activePane: PaneIdentifier
    public var primary: PaneSnapshot
    public var secondary: PaneSnapshot
    /// Every pane in reading order, when there are more than two. Older sessions have none.
    public var panes: [PaneSnapshot]?
    /// How the panes are split; nil for one pane or older sessions (one row of two when split).
    public var layout: PaneShape?
    /// The active pane's index in reading order.
    public var activeIndex: Int?

    public init(
        id: UUID,
        isPinned: Bool,
        isLocked: Bool,
        color: TabColor?,
        isSplit: Bool,
        activePane: PaneIdentifier,
        primary: PaneSnapshot,
        secondary: PaneSnapshot,
        panes: [PaneSnapshot]? = nil,
        layout: PaneShape? = nil,
        activeIndex: Int? = nil
    ) {
        self.id = id
        self.isPinned = isPinned
        self.isLocked = isLocked
        self.color = color
        self.isSplit = isSplit
        self.activePane = activePane
        self.primary = primary
        self.secondary = secondary
        self.panes = panes
        self.layout = layout
        self.activeIndex = activeIndex
    }
}

public struct ClosedTab: Codable, Equatable, Sendable {
    public var tab: TabSnapshot
    public var index: Int

    public init(tab: TabSnapshot, index: Int) {
        self.tab = tab
        self.index = index
    }
}

public struct WorkspaceSnapshot: Codable, Equatable, Sendable {
    public var tabs: [TabSnapshot]
    public var activeTabID: UUID?
    public var closedTabs: [ClosedTab]

    public init(tabs: [TabSnapshot], activeTabID: UUID?, closedTabs: [ClosedTab] = []) {
        self.tabs = tabs
        self.activeTabID = activeTabID
        self.closedTabs = closedTabs
    }
}
