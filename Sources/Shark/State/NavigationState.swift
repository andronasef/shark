import AppKit
import Observation

public enum SortField: String, CaseIterable, Identifiable, Sendable {
    case name = "Name"
    case dateModified = "Date Modified"
    case size = "Size"
    case kind = "Kind"
    case permissions = "Permissions"
    case tags = "Tags"

    public var id: String { rawValue }
}

public enum GroupField: String, CaseIterable, Identifiable, Sendable {
    case none = "None"
    case kind = "Kind"
    case dateModified = "Date Modified"

    public var id: String { rawValue }
}

/// A run of consecutive items that share one group title.
public struct ItemGroup: Identifiable, Equatable, Sendable {
    public let title: String
    public let items: [FileItem]
    public var id: String { title }
}

enum Grouping {
    /// Group order: fixed for dates (newest first), alphabetical for kinds. Sorting inside a group is unchanged.
    static func rankAndTitle(_ item: FileItem, by field: GroupField, now: Date = Date(), calendar: Calendar = .current) -> (Int, String) {
        switch field {
        case .none: return (0, "")
        case .kind:
            // A package (an app, a photo library) is a file to the user, not a folder.
            if item.isNavigableDirectory { return (0, "Folder") }
            return (0, item.kindDescription.isEmpty ? "Other" : item.kindDescription)
        case .dateModified:
            let start = calendar.startOfDay(for: now)
            let day = calendar.startOfDay(for: item.dateModified)
            let days = calendar.dateComponents([.day], from: day, to: start).day ?? 0
            switch days {
            case ..<1: return (0, "Today")
            case 1: return (1, "Yesterday")
            case 2...7: return (2, "Previous 7 Days")
            case 8...30: return (3, "Previous 30 Days")
            default: return (4, "Earlier")
            }
        }
    }

    /// Stable: items keep their incoming (sorted) order inside each group.
    static func group(_ items: [FileItem], by field: GroupField, now: Date = Date()) -> [ItemGroup] {
        guard field != .none else { return [] }
        var buckets: [String: (rank: Int, items: [FileItem])] = [:]
        for item in items {
            let (rank, title) = rankAndTitle(item, by: field, now: now)
            buckets[title, default: (rank, [])].items.append(item)
        }
        return buckets
            .sorted { a, b in
                a.value.rank != b.value.rank ? a.value.rank < b.value.rank
                    : L10n.text(a.key).localizedStandardCompare(L10n.text(b.key)) == .orderedAscending
            }
            .map { ItemGroup(title: $0.key, items: $0.value.items) }
    }
}

/// Up and Down in the icon grid. A group starts on its own row, so a vertical move cannot be a plain
/// "plus or minus columns" in the flattened item order.
enum GridNavigation {
    /// The item one row above or below `index`, keeping the column where the row has one and otherwise
    /// taking the row's last item. Crossing a group boundary lands on the nearest row of the next or
    /// previous group. Past the first row it stays put; past the last row it goes to the last item.
    /// `groups` holds each group's item count in display order; empty means one flat grid.
    static func verticalTarget(from index: Int, down: Bool, columns: Int, itemCount: Int, groups: [Int]) -> Int {
        let columns = max(1, columns)
        let sizes = groups.isEmpty ? [itemCount] : groups
        var start = 0
        for (g, count) in sizes.enumerated() {
            guard index < start + count else { start += count; continue }
            let local = index - start
            let row = local / columns, col = local % columns
            let rows = (count + columns - 1) / columns
            if down {
                if row + 1 < rows { return start + min((row + 1) * columns + col, count - 1) }
                guard g + 1 < sizes.count else { return itemCount - 1 }
                return start + count + min(col, sizes[g + 1] - 1)
            }
            if row > 0 { return start + (row - 1) * columns + col }
            guard g > 0 else { return index }
            let previousStart = start - sizes[g - 1]
            let lastRowStart = ((sizes[g - 1] - 1) / columns) * columns
            return previousStart + min(lastRowStart + col, sizes[g - 1] - 1)
        }
        return index
    }
}

public enum ViewMode: String, CaseIterable, Identifiable, Sendable {
    case grid = "Icons"
    case details = "List"
    case compact = "Columns"
    case gallery = "Gallery"
    case diskUsage = "Disk Usage"
    case mosaic = "Mosaic"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .grid: return "square.grid.2x2"
        case .details: return "list.bullet"
        case .compact: return "rectangle.split.3x1"
        case .gallery: return "macwindow"
        case .diskUsage: return "chart.pie"
        case .mosaic: return "rectangle.3.group"
        }
    }
}

@Observable
@MainActor
public final class SelectionFlag {
    public var isSelected: Bool
    init(isSelected: Bool) { self.isSelected = isSelected }
}

@Observable
@MainActor
public final class NavigationState {
    public var currentURL: URL {
        didSet {
            if currentURL != oldValue {
                statusBarTip = StatusBarTips.choose()
                EngagementPromptService.shared.recordInteraction()
                pinSearchScope(leaving: oldValue)
                expandedFolders = []
                treeChildren = [:]
                applyFolderView(refresh: false)
            }
        }
    }
    var statusBarTip = StatusBarTips.choose()
    public private(set) var backStack: [URL] = []
    public private(set) var forwardStack: [URL] = []

    public var items: [FileItem] = [] {
        didSet {
            refreshSortedItems()
            TagLibrary.shared.learn(items.flatMap(\.tags))
        }
    }
    /// `items` after the filter and sort, recomputed only when one of them changes.
    /// In List it also holds the items of every open folder, below that folder.
    public private(set) var filteredAndSortedItems: [FileItem] = []
    /// Folders opened in place in List. Cleared when the pane goes to another folder or view.
    public private(set) var expandedFolders: Set<URL> = []
    /// How deep each List row sits; empty while no folder is open.
    public private(set) var treeDepths: [URL: Int] = [:]
    @ObservationIgnored private var treeChildren: [URL: [FileItem]] = [:]
    public var selectedItemIDs: Set<URL> = [] {
        didSet {
            invalidateSelectionSummary()
            if !selectedItemIDs.isEmpty, statusBarTip != nil { statusBarTip = nil }
            if hasSelection == selectedItemIDs.isEmpty { hasSelection = !selectedItemIDs.isEmpty }
            // Only the items whose state changed notify their cell, so a click redraws two cells, not all.
            if !selectionFlags.isEmpty {
                for url in oldValue.symmetricDifference(selectedItemIDs) {
                    selectionFlags[url]?.isSelected = selectedItemIDs.contains(url)
                }
            }
        }
    }
    /// Whether anything is selected, written only when that changes, for views that need nothing more.
    public private(set) var hasSelection = false
    @ObservationIgnored private var selectionFlags: [URL: SelectionFlag] = [:]

    /// The selection state of one item, observable on its own. Cells read this instead of
    /// `selectedItemIDs`, which would make every visible cell redraw on every selection change.
    public func selectionFlag(for url: URL) -> SelectionFlag {
        if let flag = selectionFlags[url] { return flag }
        let flag = SelectionFlag(isSelected: selectedItemIDs.contains(url))
        selectionFlags[url] = flag
        return flag
    }
    /// The item keyboard navigation and Shift-click ranges start from.
    public var selectionAnchorID: URL? = nil
    /// The active cursor / lead item when extending selection with Shift+Arrow keys.
    public var selectionLeadID: URL? = nil
    /// Target URL that views should scroll into view (e.g. following keyboard selection or marquee).
    public var scrollToURL: URL? = nil
    /// File to select once its folder has loaded (set by Reveal-style open requests from other apps).
    @ObservationIgnored private var pendingReveal: URL?
    public var isLoading: Bool = false
    /// While a large folder loads its items a batch at a time: how many it holds in all.
    public private(set) var loadingTotal: Int?
    /// The folder `items` was read from; a reload of another folder shows its items as they arrive.
    @ObservationIgnored private var loadedURL: URL?
    /// Set when the folder itself could not be listed; replaces the folder contents with an error page.
    public var errorMessage: String? = nil
    /// Whether this pane shows a folder on a server. No server exists in the App Store build, so it is always false there.
    public var isRemote: Bool { currentURL.scheme == "sftp" }
    /// Set when a server folder could not be shown; the pane replaces its listing with the matching state.
    public var remoteFailure: RemoteFailure? = nil
    /// Set when a file operation (paste, drop, rename, trash, undo…) fails; shown as an alert.
    public var operationError: String? = nil
    /// The name conflict waiting for an answer; shown as a sheet by the folder view.
    public var pendingCollision: CollisionPrompt? = nil
    /// An archive Shark could not extract but Archive Utility may; shown as an alert with that choice.
    public var archiveFallback: ArchiveFallback? = nil
    @ObservationIgnored private var collisionAnswer: CheckedContinuation<(choice: CollisionChoice, applyToAll: Bool), Never>?
    /// True when the last directory load failed because macOS privacy protection (TCC) denied access.
    public var isPermissionError = false

    public var showHiddenFiles: Bool = false {
        didSet {
            // A pane that has not loaded yet reads its folder with the new value when shown, so restore
            // and duplicate must not start a read (restored server tabs would connect at launch).
            guard oldValue != showHiddenFiles, loadedURL != nil || isLoading else { return }
            Task { await refreshAfterMutation() }
        }
    }

    public var isEditingPath: Bool = false
    public var pathInputText: String = ""

    /// What ⌘L shows for this pane: `user@host:/path` for a server folder, the path otherwise.
    public var editablePathText: String {
        #if Sparkle
        if let remote = SFTPLocation(url: currentURL) { return remote.displayPath }
        #endif
        return currentURL.path
    }

    public var filterText: String = "" {
        didSet {
            guard oldValue != filterText else { return }
            // Recents and tags narrow their own list by name; only a folder search re-queries.
            if searchScope == .folder || activeTag != nil || showsRecents { refreshVisibleItems() } else { restartSearch() }
        }
    }

    /// Where the toolbar search looks: this folder and its subfolders unless the user picks This Mac.
    /// `.folder` is the instant name filter that ⌘F's Filter Current Folder uses.
    /// A server folder is only ever filtered by name: nothing recursive, and its path never reaches Spotlight.
    public var searchScope: SearchScope = .standard {
        didSet {
            if isRemote, searchScope != .folder { searchScope = .folder }
            if oldValue != searchScope { restartSearch() }
        }
    }

    /// Keeps `searchScope` right when the pane moves between a local folder and a server.
    private func pinSearchScope(leaving old: URL) {
        if isRemote {
            if searchScope != .folder { searchScope = .folder }
        } else if old.scheme == "sftp" {
            // Back on this Mac: the name typed on the server would start a Spotlight search here.
            filterText = ""
            searchScope = .standard
        }
    }
    /// Skip file contents; only names are matched.
    public var searchNameOnly = false {
        didSet { if oldValue != searchNameOnly { restartSearch() } }
    }
    /// Spotlight (or folder walk) matches; the listing shows these instead of the folder while searching.
    @ObservationIgnored var searchResults: [FileItem] = []
    public private(set) var isSearching = false
    /// Short honest status next to the count: progress of a folder walk, or what a search cannot do.
    public private(set) var searchStatus: String?
    /// Results arrive ranked; the first ordinary sort the user picks replaces that order.
    @ObservationIgnored private(set) var bestMatchOrder = true
    /// True from the first search until it ends, so typing more does not undo a sort the user chose.
    @ObservationIgnored private var searchWasActive = false
    @ObservationIgnored private var searchGeneration = 0
    @ObservationIgnored private var spotlight: SpotlightSearch?
    @ObservationIgnored private var walkTask: Task<Void, Never>?
    @ObservationIgnored private var searchDebounce: Task<Void, Never>?
    /// The latest Spotlight batch being turned into rows; an older one finishing late must not replace it.
    @ObservationIgnored private var applyTask: Task<Void, Never>?
    @ObservationIgnored private var searchItemCache: [String: FileItem] = [:]

    private var trimmedFilter: String { filterText.trimmingCharacters(in: .whitespaces) }
    /// True while the listing is search results rather than the folder's own items.
    public var isShowingSearchResults: Bool { activeTag != nil || showsRecents || (searchScope != .folder && !trimmedFilter.isEmpty) }

    /// A tag chosen in the sidebar: the listing is a live Spotlight search for files with that tag.
    public private(set) var activeTag: FileTag?

    public func showTag(_ tag: FileTag) {
        showsAirDrop = false
        activeSmartFolderID = nil
        filterText = ""
        searchScope = .standard
        showsRecents = false
        activeTag = tag
        restartSearch()
    }

    /// What the listing is, when it is not the folder in `currentURL`: Recents, a tag or a Smart Folder.
    /// Path bars, the tab, the toolbar and the inspector show this instead of the folder the view came from.
    public var locationTitle: String? {
        if showsAirDrop { return L10n.text("AirDrop") }
        if showsRecents { return L10n.text("Recents") }
        if let activeTag { return activeTag.displayName }
        if let id = activeSmartFolderID, isShowingSearchResults {
            return SmartFolderStore.shared.items.first { $0.id == id }?.name
        }
        return nil
    }

    /// `folder — host` for the tab and the window when this pane is on a server; nil for a local pane.
    /// While the server connects and nothing is listed yet it is the host with an ellipsis. `locationTitle`
    /// stays nil for a remote pane, because a non-nil value switches the path bars to their virtual-place look.
    public var remoteTitle: String? {
        #if Sparkle
        guard let remote = SFTPLocation(url: currentURL) else { return nil }
        if items.isEmpty, SFTPConnections.shared.state(for: remote.server) == .connecting {
            return remote.server.displayName + "…"
        }
        return remote.title
        #else
        return nil
        #endif
    }

    public var locationSymbol: String {
        if showsAirDrop { return "dot.radiowaves.left.and.right" }
        if showsRecents { return "clock" }
        return activeTag != nil ? "tag" : "magnifyingglass"
    }

    /// The Recents place: the last 100 files and folders used, newest first. Virtual, like a tag search.
    public private(set) var showsRecents = false

    /// The AirDrop place: a send page in place of the listing, like Finder's AirDrop window.
    public private(set) var showsAirDrop = false
    /// The files selected when the AirDrop page opened, offered there for sending. The selection itself is
    /// cleared, so menu commands (Move to Trash, Rename…) can't act on files the page hides.
    public private(set) var airDropCandidates: [URL] = []

    public func showAirDrop() {
        let selected = selectedItems.map(\.url)
        endSearch()
        airDropCandidates = selected
        selectedItemIDs.removeAll()
        renamingItemURL = nil
        showsAirDrop = true
    }

    public func showRecents() {
        showsAirDrop = false
        activeSmartFolderID = nil
        filterText = ""
        searchScope = .standard
        activeTag = nil
        showsRecents = true
        restartSearch()
    }

    public var viewMode: ViewMode = .grid {
        didSet {
            guard oldValue != viewMode else { return }
            // Columns and Gallery draw no group headers, so they keep the plain sorted order.
            if groupField != .none, !updatingSort { refreshVisibleItems() }
            if oldValue == .details, !expandedFolders.isEmpty {
                expandedFolders = []
                treeChildren = [:]
                refreshVisibleItems()
            }
            rememberFolderView()
        }
    }
    public var iconSize: CGFloat = 80.0 {
        didSet { if oldValue != iconSize { rememberFolderView() } }
    }

    public var sortField: SortField = .name {
        didSet {
            guard oldValue != sortField else { return }
            if !updatingSort { bestMatchOrder = false; refreshSortedItems() }
            rememberFolderView()
        }
    }
    public var sortAscending: Bool = true {
        didSet {
            guard oldValue != sortAscending else { return }
            if !updatingSort { bestMatchOrder = false; refreshSortedItems() }
            rememberFolderView()
        }
    }
    public var gridColumnCount: Int = 1
    /// Mosaic's rows as item ranges, set by the view, for Up and Down.
    @ObservationIgnored public var mosaicRows: [Range<Int>] = []
    public var groupField: GroupField = .none {
        didSet {
            guard oldValue != groupField else { return }
            if !updatingSort { refreshVisibleItems() }
            rememberFolderView()
        }
    }
    /// Non-empty only while grouping is on; `filteredAndSortedItems` is already in this visible order.
    public private(set) var itemGroups: [ItemGroup] = []

    // Explorer Ergonomics additions
    public var renamingItemURL: URL? = nil
    public var requestedNewItemType: NewItemType? = nil {
        didSet {
            guard requestedNewItemType != nil, isShowingSearchResults else { return }
            requestedNewItemType = nil
            operationError = L10n.text("Search results are not a folder. Close the search, then create the item in a folder.")
        }
    }
    public var isBottomPathBarVisible: Bool = true
    public var activeOperationProgress: Double? = nil
    public var activeOperationTitle: String? = nil {
        didSet { if activeOperationTitle != nil { statusBarTip = nil } }
    }
    /// Stops the running operation shown in the status bar; nil when it can't be cancelled.
    public private(set) var cancelActiveOperation: (() -> Void)? = nil

    /// Copies in progress; moves are instant on one volume and have no list entry.
    public private(set) var transfers: [TransferOperation] = []

    private let fileSystemService: FileSystemService
    /// Set by a new split pane too, so opening one doesn't count as visiting its folder.
    var lastRecordedVisit: URL?
    @ObservationIgnored private var sortedItems: [FileItem] = []
    @ObservationIgnored private var visibleIndices: [URL: Int] = [:]
    @ObservationIgnored private var cachedSelectedItems: [FileItem]?
    /// Set while several view settings change at once (a sort change, a folder's remembered view): none refreshes alone.
    @ObservationIgnored private var updatingSort = false
    @ObservationIgnored private let folderViews: FolderViewStore?
    /// False while a change comes from the app (a folder's remembered view, a restored session), not the user.
    @ObservationIgnored private var remembersChanges = true
    @ObservationIgnored private var folderViewObserver: NSObjectProtocol?
    @ObservationIgnored private var reloadTask: Task<[FileItem], any Error>?
    @ObservationIgnored private var reloadID = UUID()
    @ObservationIgnored private var downloadRefreshID = UUID()
    @ObservationIgnored private var scheduledReload: Task<Void, Never>?
    @ObservationIgnored private let readDirectory: @Sendable (URL, Bool, @escaping @Sendable ([FileItem], Int) async -> Void) async throws -> [FileItem]

    public init(
        initialURL: URL? = nil,
        fileSystemService: FileSystemService = .shared,
        defaults: UserDefaults = .standard,
        folderViews: FolderViewStore? = FolderViewStore.shared
    ) {
        self.folderViews = folderViews
        let initial = initialURL ?? FileManager.default.homeDirectoryForCurrentUser
        self.currentURL = Self.canonical(initial)
        self.viewMode = DefaultViewModeSetting.preferredViewMode(in: defaults)
        self.showHiddenFiles = defaults.bool(forKey: "showHiddenFilesByDefault")
        self.fileSystemService = fileSystemService
        self.readDirectory = { url, hidden, onBatch in
            #if Sparkle
            // A server folder is read from the server on every load; there is no cache to go stale.
            if url.scheme == "sftp" { return try await SFTPService.shared.list(url, showHidden: hidden) }
            #endif
            return try await fileSystemService.contentsOfDirectory(at: url, showHidden: hidden, onBatch: onBatch)
        }
        self.pathInputText = self.editablePathText
        if isRemote { searchScope = .folder }
        observeTagLibrary()
        applyFolderView(refresh: false)
        observeFolderViews()
    }

    init(
        initialURL: URL,
        readDirectory: @escaping @Sendable (URL, Bool) async throws -> [FileItem],
        defaults: UserDefaults = .standard,
        folderViews: FolderViewStore? = FolderViewStore.shared
    ) {
        self.folderViews = folderViews
        currentURL = Self.canonical(initialURL)
        viewMode = DefaultViewModeSetting.preferredViewMode(in: defaults)
        showHiddenFiles = defaults.bool(forKey: "showHiddenFilesByDefault")
        fileSystemService = .shared
        self.readDirectory = { url, hidden, _ in try await readDirectory(url, hidden) }
        pathInputText = editablePathText
        if isRemote { searchScope = .folder }
        observeTagLibrary()
        applyFolderView(refresh: false)
        observeFolderViews()
    }

    var viewSettings: FolderViewSettings {
        FolderViewSettings(viewMode: viewMode, sortField: sortField, sortAscending: sortAscending, iconSize: iconSize, groupField: groupField)
    }

    /// Shows this folder's remembered view, or the defaults. A folder load follows every navigation and re-sorts
    /// through `items`, so only a reset of open panes (`refresh`) sorts again here.
    private func applyFolderView(refresh: Bool) {
        guard let folderViews, let key = FolderViewStore.key(for: currentURL) else { return }
        let settings = folderViews.settings(for: key) ?? folderViews.globalDefault
        guard settings != viewSettings else { return }
        remembersChanges = false
        updatingSort = true
        viewMode = settings.viewMode
        sortField = settings.sortField
        sortAscending = settings.sortAscending
        iconSize = settings.iconSize
        groupField = settings.groupField
        updatingSort = false
        remembersChanges = true
        if refresh { refreshSortedItems() }
    }

    /// Saves a change the user made, but never for a place that is not one folder.
    private func rememberFolderView() {
        guard remembersChanges, let folderViews, !isShowingSearchResults, !showsAirDrop,
              let key = FolderViewStore.key(for: currentURL) else { return }
        folderViews.set(viewSettings, for: key)
    }

    /// Runs `change` without saving it as the folder's choice (restoring a session, copying a tab).
    func withoutRemembering(_ change: () -> Void) {
        let before = remembersChanges
        remembersChanges = false
        change()
        remembersChanges = before
    }

    private func observeFolderViews() {
        guard let folderViews else { return }
        folderViewObserver = NotificationCenter.default.addObserver(forName: FolderViewStore.didReset, object: folderViews, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyFolderView(refresh: true) }
        }
    }

    @ObservationIgnored private var tagObserver: NSObjectProtocol?

    /// A tag renamed, recolored or deleted elsewhere: its listing follows it, and a deleted one closes.
    private func observeTagLibrary() {
        tagObserver = NotificationCenter.default.addObserver(forName: TagLibrary.changed, object: nil, queue: .main) { [weak self] note in
            let old = note.userInfo?["old"] as? String
            let new = note.userInfo?["new"] as? FileTag
            MainActor.assumeIsolated {
                guard let self else { return }
                if let active = self.activeTag, let old, FileTag.sameName(active.name, old) {
                    if let new { self.showTag(new) } else { self.endSearch() }
                } else if self.isShowingSearchResults {
                    self.restartSearch()
                }
            }
        }
    }

    /// A closed tab must not leave a Spotlight query or a folder scan running for nobody.
    isolated deinit {
        spotlight?.stop()
        walkTask?.cancel()
        applyTask?.cancel()
        searchDebounce?.cancel()
        scheduledReload?.cancel()
        tagObserver.map(NotificationCenter.default.removeObserver)
        folderViewObserver.map(NotificationCenter.default.removeObserver)
    }

    public func setSort(field: SortField, ascending: Bool) {
        bestMatchOrder = false
        guard field != sortField || ascending != sortAscending else { return }
        updatingSort = true
        sortField = field
        sortAscending = ascending
        updatingSort = false
        refreshSortedItems()
    }

    /// Back also closes a tag, Recents or search view, so it works with no history.
    public var canGoBack: Bool {
        !backStack.isEmpty || isShowingSearchResults
    }

    public var canGoForward: Bool {
        !forwardStack.isEmpty
    }

    public var canGoUp: Bool {
        #if Sparkle
        if let remote = SFTPLocation(url: currentURL) { return remote.parent != nil }
        #endif
        return currentURL.path != "/" && currentURL.deletingLastPathComponent().path != currentURL.path
    }

    /// One spelling per folder, so Back, Forward and Up compare equal to where the user was. `standardizedFileURL`
    /// does nothing for an sftp URL, which keeps trailing slashes and its own encoding.
    private static func canonical(_ url: URL) -> URL {
        #if Sparkle
        if let remote = SFTPLocation(url: url) { return remote.url }
        #endif
        return url.standardizedFileURL
    }

    /// Selected items in display order, reused until the selection or visible listing changes.
    public var selectedItems: [FileItem] {
        let selected = selectedItemIDs
        let displayed = filteredAndSortedItems
        if let cachedSelectedItems { return cachedSelectedItems }
        let result: [FileItem]
        if selected.count == displayed.count, selected.allSatisfy({ visibleIndices[$0] != nil }) {
            result = displayed
        } else {
            result = selected.compactMap { visibleIndices[$0] }.sorted().map { displayed[$0] }
        }
        cachedSelectedItems = result
        return result
    }

    /// nil means unknown: a selected folder has no calculated size yet, so it is never shown as Zero KB.
    public var selectedTotalSize: Int64? {
        selectedTotalSize(using: .shared)
    }

    /// Read the observable calculator every time so completed/repeated scans refresh the status bar.
    func selectedTotalSize(using calculator: FolderSizeCalculator) -> Int64? {
        var total: Int64 = 0
        for item in selectedItems {
            if item.isDirectory {
                guard let size = calculator.size(for: item.url) else { return nil }
                total += size
            } else {
                total += item.fileSize
            }
        }
        return total
    }

    func isCalculatingSelection(using calculator: FolderSizeCalculator = .shared) -> Bool {
        selectedItems.contains { $0.isDirectory && calculator.isCalculating(url: $0.url) }
    }

    func contextItems(for clicked: FileItem) -> [FileItem] {
        selectedItemIDs.contains(clicked.url) ? selectedItems : [clicked]
    }

    private func invalidateSelectionSummary() {
        cachedSelectedItems = nil
    }

    public func navigateTo(_ url: URL) {
        let standardized = Self.canonical(url)
        guard standardized != currentURL else {
            // Choosing the folder a tag or Recents view was opened from just closes that view.
            if activeTag != nil || showsRecents || showsAirDrop { endSearch() }
            return
        }

        endSearch()
        backStack.append(currentURL)
        forwardStack.removeAll()
        currentURL = standardized
        pathInputText = editablePathText
        selectedItemIDs.removeAll()
        renamingItemURL = nil
    }

    /// Selects `url` in the current listing, or as soon as its folder finishes loading.
    func reveal(_ url: URL) {
        endSearch()
        pendingReveal = url.standardizedFileURL
        applyPendingReveal()
    }

    private func applyPendingReveal() {
        guard let target = pendingReveal,
              let item = items.first(where: { $0.id.standardizedFileURL == target }) else { return }
        pendingReveal = nil
        selectOnly(item)
    }

    /// The Smart Folder whose results are showing, for the sidebar highlight.
    var activeSmartFolderID: UUID?

    /// A deep search (Subfolders or This Mac) can be saved; tag and Recents views cannot.
    public var canSaveSmartFolder: Bool {
        searchScope != .folder && !trimmedFilter.isEmpty && activeTag == nil && !showsRecents
    }

    /// Stores the running search as a sidebar entry; results stay live, only the definition is saved.
    func saveSmartFolder(named name: String) {
        guard canSaveSmartFolder else { return }
        let folder = SmartFolder(name: name, query: trimmedFilter, scope: searchScope,
                                 rootPath: searchScope == .subfolders ? currentURL.path : nil, nameOnly: searchNameOnly)
        SmartFolderStore.shared.add(folder)
        activeSmartFolderID = folder.id
    }

    func showSmartFolder(_ folder: SmartFolder) {
        if folder.rootIsMissing {
            operationError = L10n.format("The folder for “%@” is missing: %@", folder.name, folder.rootPath ?? "")
            return
        }
        if let root = folder.rootURL { navigateTo(root) }
        showsAirDrop = false
        activeTag = nil
        showsRecents = false
        searchNameOnly = folder.nameOnly
        searchScope = folder.scope
        filterText = folder.query
        activeSmartFolderID = folder.id
    }

    /// Closes the search and shows the folder it was started from.
    public func endSearch() {
        showsAirDrop = false
        airDropCandidates = []
        activeSmartFolderID = nil
        if activeTag != nil || showsRecents { activeTag = nil; showsRecents = false; restartSearch() }
        guard searchScope != .standard || !filterText.isEmpty else { return }
        searchScope = .standard
        filterText = ""
    }

    public func goBack() {
        if isShowingSearchResults || showsAirDrop { return endSearch() }
        guard canGoBack, let previous = backStack.popLast() else { return }
        forwardStack.append(currentURL)
        currentURL = previous
        pathInputText = editablePathText
        selectedItemIDs.removeAll()
        renamingItemURL = nil
    }

    public func goForward() {
        guard canGoForward, let next = forwardStack.popLast() else { return }
        endSearch()
        backStack.append(currentURL)
        currentURL = next
        pathInputText = editablePathText
        selectedItemIDs.removeAll()
        renamingItemURL = nil
    }

    /// The disk at `volume` is gone: a pane inside it goes to the home folder, Back and Forward forget it,
    /// and a pane listing it, or a folder opened in place on it, reads again.
    func leaveVolume(_ volume: URL) {
        let root = volume.standardizedFileURL.path
        guard root != "/" else { return }
        func isInside(_ url: URL) -> Bool {
            guard url.isFileURL else { return false }
            let path = url.standardizedFileURL.path
            return path == root || path.hasPrefix(root + "/")
        }
        let wasInside = isInside(currentURL)
        if wasInside { navigateTo(FileManager.default.homeDirectoryForCurrentUser) }
        backStack.removeAll(where: isInside)
        forwardStack.removeAll(where: isInside)
        if !wasInside, currentURL.standardizedFileURL.path == volume.standardizedFileURL.deletingLastPathComponent().path
            || expandedFolders.contains(where: isInside) {
            requestReload()
        }
    }

    public func goUp() {
        guard canGoUp else { return }
        #if Sparkle
        if let remote = SFTPLocation(url: currentURL) {
            if let parent = remote.parent { navigateTo(parent.url) }
            return
        }
        #endif
        let parent = currentURL.deletingLastPathComponent()
        guard parent.path != currentURL.path else { return }
        navigateTo(parent)
    }

    public func zoomIn(by amount: CGFloat = 16.0) {
        iconSize = min(192.0, iconSize + amount)
    }

    public func zoomOut(by amount: CGFloat = 16.0) {
        iconSize = max(48.0, iconSize - amount)
    }

    public func adjustZoom(delta: CGFloat) {
        // Normalize discrete mouse wheel vs continuous trackpad gestures
        let step: CGFloat
        if abs(delta) > 5.0 {
            // Trackpad swipe or large wheel flick
            step = (delta > 0 ? 1 : -1) * 8.0
        } else {
            step = (delta > 0 ? 1 : -1) * 4.0
        }
        let newSize = max(48.0, min(192.0, iconSize + step))
        iconSize = newSize
    }

    public func resetZoom() {
        iconSize = 80.0
    }

    /// Coalesces filesystem event bursts; explicit reloads still take effect immediately.
    public func requestReload() {
        scheduledReload?.cancel()
        scheduledReload = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            self.scheduledReload = nil
            await self.reloadCurrentDirectory()
        }
    }

    /// After a file operation: reload the folder, and run a tag, Recents or deep search again so removed
    /// and renamed files leave the results.
    func refreshAfterMutation() async {
        await reloadCurrentDirectory()
        if isShowingSearchResults { restartSearch() }
    }

    // MARK: - Folders opened in place (List)

    /// Opens or closes `folder` in place in List. Its items are read when it opens.
    public func toggleExpanded(_ folder: FileItem) async {
        guard folder.isNavigableDirectory, !isShowingSearchResults else { return }
        if expandedFolders.contains(folder.url) {
            expandedFolders.remove(folder.url)
            refreshVisibleItems()
            return
        }
        expandedFolders.insert(folder.url)
        if treeChildren[folder.url] == nil {
            let read = (try? await readDirectory(folder.url, showHiddenFiles, { _, _ in })) ?? []
            guard expandedFolders.contains(folder.url) else { return }
            treeChildren[folder.url] = read
        }
        refreshVisibleItems()
    }

    /// List's Right and Left arrows, like Finder: Right opens the selected folder, Left closes it,
    /// or from inside a folder, goes to that folder's row. Otherwise they move like Up and Down.
    public func treeArrow(right: Bool) async {
        guard let lead = selectedItems.last else { return right ? selectNextItem(extendingSelection: false) : selectPreviousItem(extendingSelection: false) }
        let open = expandedFolders.contains(lead.url)
        if right, lead.isNavigableDirectory, !open {
            await toggleExpanded(lead)
        } else if right, open, treeChildren[lead.url] == nil {
            return  // still being read (a slow server): a second → waits instead of moving the selection down
        } else if !right, open {
            await toggleExpanded(lead)
        } else if !right, let depth = treeDepths[lead.url], let index = visibleIndices[lead.url],
                  let parent = filteredAndSortedItems[..<index].last(where: { (treeDepths[$0.url] ?? 0) < depth }) {
            selectOnly(parent)
        } else if right {
            selectNextItem(extendingSelection: false)
        } else {
            selectPreviousItem(extendingSelection: false)
        }
    }

    /// Re-reads every open folder, dropping ones that are gone, so the tree follows changes.
    private func reloadTreeChildren(hidden: Bool) async {
        let reading = expandedFolders
        var fresh: [URL: [FileItem]] = [:]
        for folder in reading {
            if let read = try? await readDirectory(folder, hidden, { _, _ in }) { fresh[folder] = read }
        }
        // Folders opened or closed while this read (slow on a server) are left as the user just set them.
        for folder in reading {
            if let read = fresh[folder] {
                if expandedFolders.contains(folder) { treeChildren[folder] = read }
            } else {
                treeChildren[folder] = nil
                expandedFolders.remove(folder)
            }
        }
        for folder in treeChildren.keys where !expandedFolders.contains(folder) { treeChildren[folder] = nil }
    }

    public func reloadCurrentDirectory() async {
        scheduledReload?.cancel()
        scheduledReload = nil
        reloadTask?.cancel()
        let id = UUID()
        reloadID = id
        isLoading = true
        errorMessage = nil
        isPermissionError = false
        remoteFailure = nil
        #if Sparkle
        if let remote = SFTPLocation(url: currentURL) {
            // After Disconnect the pane stays on its Disconnected state; only Reconnect brings the server back.
            if remoteDisconnected {
                isLoading = false
                items = []
                loadedURL = currentURL
                return
            }
            let wasConnected = SFTPConnections.shared.state(for: remote.server) == .connected
            do {
                try await SFTPConnections.shared.ensureConnected(remote.server)
            } catch {
                guard reloadID == id, !(error is CancellationError) else { return }
                isLoading = false
                remoteFailure = RemoteFailure.classify(error, server: remote.server, wasConnected: wasConnected)
                items = []
                loadedURL = currentURL
                return
            }
        }
        // A server's home folder is shown by its real path. If the lookup fails, listing reports the same error.
        if let home = SFTPLocation(url: currentURL), home.isHome,
           let path = try? await SFTPService.shared.homePath(home.server) {
            guard reloadID == id else { return }
            if SFTPLocation(url: currentURL) == home {
                currentURL = SFTPLocation(server: home.server, path: path).url
                pathInputText = editablePathText
            }
        }
        #endif
        let url = currentURL
        let hidden = showHiddenFiles
        if url.isFileURL { SecurityScopedBookmarkManager.shared.ensureAccess(to: url) }
        let reader = readDirectory
        let isNewFolder = loadedURL != url
        // A new folder shows its first items while the rest load, rather than the old folder's.
        let onBatch: @Sendable ([FileItem], Int) async -> Void = { @MainActor [weak self] partial, total in
            guard let self, isNewFolder, self.reloadID == id, self.currentURL == url else { return }
            self.items = partial
            self.loadingTotal = total
            self.applyPendingReveal()
        }
        let task = Task { try await reader(url, hidden, onBatch) }
        reloadTask = task
        if isNewFolder {
            // A slow folder shows the loading view instead of leaving the old folder on screen.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(200))
                guard let self, self.reloadID == id, self.isLoading, self.loadingTotal == nil else { return }
                self.items = []
            }
        }
        defer {
            if reloadID == id { isLoading = false; loadingTotal = nil; reloadTask = nil }
        }
        do {
            let fetchedItems = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: { task.cancel() }
            guard reloadID == id, url == currentURL, !Task.isCancelled, !task.isCancelled else { return }
            if !expandedFolders.isEmpty { await reloadTreeChildren(hidden: hidden) }
            guard reloadID == id, url == currentURL else { return }
            items = fetchedItems
            loadedURL = url
            applyPendingReveal()
            // Remote locations never reach Recent Folders or Recents.
            if lastRecordedVisit != url, url.isFileURL {
                lastRecordedVisit = url
                RecentFoldersService.shared.recordVisit(to: url)
                RecentItems.record(url)
            }
        } catch {
            guard reloadID == id, url == currentURL, !Task.isCancelled, !(error is CancellationError) else { return }
            items = []
            loadedURL = url
            #if Sparkle
            if let remote = SFTPLocation(url: url) {
                // The server answered a moment ago, so a connection error now means it dropped.
                let failure = RemoteFailure.classify(error, server: remote.server, wasConnected: true)
                remoteFailure = failure
                if failure == .connectionLost { SFTPConnections.shared.noteDropped(remote.server) }
                return
            }
            #endif
            errorMessage = error.localizedDescription
            isPermissionError = FileSystemService.isPermissionDenied(error)
        }
    }

    #if Sparkle
    /// ⌘L on a server folder: a path on this server, `~`, a relative path, or an address, which opens that server in
    /// this pane (the new server's own connect states take over from there).
    func commitRemotePathInput(_ text: String) async {
        guard let current = SFTPLocation(url: currentURL) else { return }
        // Only `~` needs the server: it asks where home is, and a failed lookup falls back to the home location.
        let home = RemotePathInput.needsHome(text) ? try? await SFTPService.shared.homePath(current.server) : nil
        guard let target = RemotePathInput.resolve(text, from: current, home: home) else {
            errorMessage = L10n.format("Path not found: %@", L10n.literal(text))
            return
        }
        navigateTo(target.url)
    }

    /// Runs the connection again from the pane and lists the folder the pane was already in.
    func reconnect() {
        remoteFailure = nil
        if let remote = SFTPLocation(url: currentURL) { SFTPConnections.shared.allowReconnect(remote.server) }
        Task { await reloadCurrentDirectory() }
    }

    /// Opens a link on the server when it leads to a folder. The pane goes to the link's own path (a logical
    /// path, like a Finder alias folder), and the server decides where it really points. Returns false when
    /// the link is not a folder or the server could not be asked, so the caller opens it as a file.
    func openRemoteSymlink(_ item: FileItem, using open: ((URL) -> Void)? = nil) async -> Bool {
        guard let link = SFTPLocation(url: item.url) else { return false }
        do {
            guard try await SFTPService.shared.isDirectory(link) else { return false }
        } catch {
            guard !(error is CancellationError) else { return false }
            let failure = RemoteFailure.classify(error, server: link.server, wasConnected: true)
            remoteFailure = failure
            if failure == .connectionLost { SFTPConnections.shared.noteDropped(link.server) }
            return false
        }
        if let open { open(item.url) } else { navigateTo(item.url) }
        return true
    }

    /// The Cancel button of the Connecting state: ssh is stopped and the pane says it is not connected.
    func cancelConnecting() {
        guard let remote = SFTPLocation(url: currentURL) else { return }
        remoteFailure = .notConnected
        Task { await SFTPConnections.shared.cancel(remote.server) }
    }

    /// The user disconnected this pane's server; the pane shows Disconnected instead of reconnecting by itself.
    var remoteDisconnected: Bool {
        guard let remote = SFTPLocation(url: currentURL) else { return false }
        return SFTPConnections.shared.state(for: remote.server) == .disconnected(byUser: true)
    }
    #endif

    /// Requests user authorization to browse the current directory via NSOpenPanel.
    /// Under App Sandbox, this allows the user to grant read-write access and persists a security-scoped bookmark.
    public func requestFolderAccess() async {
        let granted = await SecurityScopedBookmarkManager.shared.promptUserForAccess(to: currentURL)
        if granted {
            await reloadCurrentDirectory()
        }
    }

    public func commitPathInput() {
        isEditingPath = false
        #if Sparkle
        if isRemote {
            let text = pathInputText
            Task { await commitRemotePathInput(text) }
            return
        }
        #endif
        if let resolved = fileSystemService.resolvePath(pathInputText) {
            navigateTo(resolved)
        } else {
            errorMessage = L10n.format("Path not found: %@", L10n.literal(pathInputText))
        }
    }

    private func refreshSortedItems() {
        var result = isShowingSearchResults ? searchResults : items
        if isShowingSearchResults && bestMatchOrder {
            sortedItems = result
            return refreshVisibleItems()
        }
        sortedItems = sortedForDisplay(result)
        refreshVisibleItems()
    }

    /// Folders first, then the pane's sort field and direction.
    private func sortedForDisplay(_ unsorted: [FileItem]) -> [FileItem] {
        let field = sortField
        let ascending = sortAscending
        // Sorting indices moves Ints instead of copying whole FileItems on every swap.
        return unsorted.indices.sorted { a, b in
            let itemA = unsorted[a], itemB = unsorted[b]
            if itemA.isDirectory != itemB.isDirectory {
                return itemA.isDirectory
            }

            switch field {
            case .name:
                let comp = itemA.name.localizedStandardCompare(itemB.name)
                return ascending ? comp == .orderedAscending : comp == .orderedDescending
            case .dateModified:
                return ascending
                    ? itemA.dateModified < itemB.dateModified
                    : itemA.dateModified > itemB.dateModified
            case .size:
                return ascending
                    ? itemA.fileSize < itemB.fileSize
                    : itemA.fileSize > itemB.fileSize
            case .kind:
                let comp = itemA.kindDescription.localizedStandardCompare(itemB.kindDescription)
                return ascending ? comp == .orderedAscending : comp == .orderedDescending
            case .tags:
                let comp = itemA.tagsSortKey.localizedStandardCompare(itemB.tagsSortKey)
                return ascending ? comp == .orderedAscending : comp == .orderedDescending
            case .permissions:
                let comp = itemA.permissionsString.localizedStandardCompare(itemB.permissionsString)
                return ascending ? comp == .orderedAscending : comp == .orderedDescending
            }
        }.map { unsorted[$0] }
    }

    private func refreshVisibleItems() {
        invalidateSelectionSummary()
        // Spotlight already matched a deep search; a tag or Recents list is narrowed by name instead.
        let narrowedByName = !filterText.isEmpty && (!isShowingSearchResults || activeTag != nil || showsRecents)
        var visible = narrowedByName ? sortedItems.filter { $0.name.localizedStandardContains(filterText) } : sortedItems
        itemGroups = Grouping.group(visible, by: [.grid, .details].contains(viewMode) ? groupField : .none)
        if viewMode == .details, !expandedFolders.isEmpty, !isShowingSearchResults {
            // Open folders list their items right below them, inside the same group.
            var depths: [URL: Int] = [:]
            func flatten(_ items: [FileItem]) -> [FileItem] {
                let rows = TreeRows.flatten(items, children: treeChildren, expanded: expandedFolders, sort: sortedForDisplay)
                for row in rows where row.depth > 0 { depths[row.item.url] = row.depth }
                return rows.map(\.item)
            }
            if itemGroups.isEmpty {
                visible = flatten(visible)
            } else {
                itemGroups = itemGroups.map { ItemGroup(title: $0.title, items: flatten($0.items)) }
            }
            treeDepths = depths
        } else if !treeDepths.isEmpty {
            treeDepths = [:]
        }
        let result = itemGroups.isEmpty ? visible : itemGroups.flatMap(\.items)
        filteredAndSortedItems = result
        var indices: [URL: Int] = [:]
        indices.reserveCapacity(result.count)
        for (index, item) in result.enumerated() { indices[item.id] = index }
        visibleIndices = indices
        if selectionFlags.count > indices.count { selectionFlags = selectionFlags.filter { indices[$0.key] != nil } }

        // Never keep hidden or vanished items selected: a later Trash or Cut would act on
        // files the user can't see.
        if !selectedItemIDs.allSatisfy({ indices[$0] != nil }) {
            selectedItemIDs = selectedItemIDs.filter { indices[$0] != nil }
        }
    }

    // MARK: - Tags

    /// Adds `tag` to the items, or removes it when every one already has it. One undo step.
    public func toggleTag(_ tag: FileTag, on targets: [FileItem]) async {
        await retag(targets) { urls in try TagStore.toggle(tag, on: urls) }
    }

    /// Replaces the tags of the items with exactly `names`.
    public func setTags(_ names: [String], on targets: [FileItem]) async {
        await retag(targets) { urls in try TagStore.set(names: names, on: urls) }
    }

    /// Asks for the tag names (comma separated) and sets exactly those on the items.
    public func editTags(_ targets: [FileItem]) async {
        guard !targets.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = L10n.text("Tags")
        alert.informativeText = L10n.text("Separate tags with commas. Red, Orange, Yellow, Green, Blue, Purple and Gray are Finder's colored tags.")
        let common = targets.map { Set($0.tags.map(\.name)) }.reduce(nil as Set<String>?) { $0?.intersection($1) ?? $1 } ?? []
        let ordered = targets[0].tags.map(\.name).filter(common.contains)
        let field = NSTextField(string: ordered.joined(separator: ", "))
        field.frame = NSRect(x: 0, y: 0, width: 280, height: 24)
        alert.accessoryView = field
        alert.addButton(withTitle: L10n.text("Save"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let names = field.stringValue.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let unique = names.reduce(into: [String]()) { list, name in if !list.contains(where: { FileTag.sameName($0, name) }) { list.append(name) } }
        // Several items keep their other tags; one item is set to exactly what was typed.
        if targets.count == 1 {
            await setTags(unique, on: targets)
        } else {
            let removed = common.filter { name in !unique.contains { FileTag.sameName($0, name) } }
            await retag(targets) { urls in
                var changed: [(url: URL, previous: [FileTag])] = []
                for url in urls {
                    let before = TagStore.read(url)
                    var updated = before.filter { !removed.contains($0.name) }
                    for name in unique where !updated.contains(where: { FileTag.sameName($0.name, name) }) {
                        updated.append(FileTag.resolve(name))
                    }
                    do { try TagStore.write(updated, to: url) } catch { throw PartialTagWrite(changed: changed, underlying: error) }
                    changed.append((url: url, previous: before))
                }
                return changed
            }
        }
    }

    private func retag(_ targets: [FileItem], _ change: @escaping @Sendable ([URL]) throws -> [(url: URL, previous: [FileTag])]) async {
        let urls = targets.map(\.url)
        guard !urls.isEmpty else { return }
        var changed: [(url: URL, previous: [FileTag])] = []
        do {
            changed = try await Task.detached { try change(urls) }.value
        } catch {
            // Items written before the failure stay retagged, so they must stay undoable.
            if let partial = error as? PartialTagWrite { changed = partial.changed }
            operationError = L10n.format("%@ failed: %@", L10n.text("Tags"), error.localizedDescription)
        }
        let after = changed.map { (url: $0.url, before: $0.previous, after: TagStore.read($0.url)) }
        let real = after.filter { $0.before != $0.after }
        if !real.isEmpty { FileUndoService.shared.record(.retag(changes: real)) }
        await reloadCurrentDirectory()
        if isShowingSearchResults { restartSearch() }
    }

    // MARK: - Search

    private func restartSearch() {
        // A Smart Folder stays selected only while the search still is its saved definition.
        if let id = activeSmartFolderID {
            let folder = SmartFolderStore.shared.items.first { $0.id == id }
            if folder == nil || folder?.query != trimmedFilter || folder?.scope != searchScope || folder?.nameOnly != searchNameOnly {
                activeSmartFolderID = nil
            }
        }
        searchGeneration += 1
        spotlight?.stop(); spotlight = nil
        walkTask?.cancel(); walkTask = nil
        applyTask?.cancel(); applyTask = nil
        searchDebounce?.cancel()
        searchResults = []
        searchItemCache = [:]
        searchStatus = nil
        let text = trimmedFilter
        guard activeTag != nil || showsRecents || (searchScope != .folder && !text.isEmpty) else {
            isSearching = false
            searchWasActive = false
            refreshSortedItems()
            return
        }
        if !searchWasActive { bestMatchOrder = true; searchWasActive = true }
        isSearching = true
        refreshSortedItems()
        let generation = searchGeneration
        searchDebounce = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let self, generation == self.searchGeneration else { return }
            self.beginSearch(text, generation: generation)
        }
    }

    private func beginSearch(_ text: String, generation: Int) {
        if let virtual = virtualQuery {
            let live = SpotlightSearch()
            spotlight = live
            let recents = showsRecents
            if recents { live.resultLimit = RecentItems.limit }
            live.onResults = { [weak self] paths in
                if recents { self?.applyRecents(paths, generation: generation) } else { self?.applySpotlight(paths, generation: generation) }
            }
            live.onFinish = { [weak self] count in
                guard let self, generation == self.searchGeneration else { return }
                // `searchResults` is filled asynchronously and still empty here, so ask Spotlight how many it found.
                guard count == 0 else { self.isSearching = false; return }
                // Spotlight has nothing (it is off, or the tag is unused): read the files instead, and stop the
                // live query so a later update cannot replace what the walk finds. A new generation drops any
                // Spotlight batch still being built.
                self.spotlight?.stop(); self.spotlight = nil
                self.searchGeneration += 1
                if recents { self.scanRecents(generation: self.searchGeneration) }
                else { self.scanWorkingFolders(accept: virtual.accept, generation: self.searchGeneration) }
            }
            live.start(predicate: virtual.predicate, scopeURL: nil, sortKey: virtual.sortKey, ascending: virtual.ascending)
            return
        }
        let scope = searchScope
        let root = scope == .subfolders ? currentURL : nil
        // Names come from Shark's own index, instantly and whether or not Spotlight is on.
        if searchNameOnly, NameIndex.shared.isReady, NameIndex.covers(root ?? URL(fileURLWithPath: "/")) {
            searchFromNameIndex(text, under: root, generation: generation)
            return
        }
        if scope == .subfolders, !SpotlightIndex.isIndexed(currentURL) {
            searchStatus = L10n.text("Names only: this volume is not indexed.")
            walkNames(text, under: currentURL, generation: generation)
            return
        }
        let live = SpotlightSearch()
        spotlight = live
        live.onResults = { [weak self] paths in self?.applySpotlight(paths, generation: generation) }
        live.onFinish = { [weak self] count in
            guard let self, generation == self.searchGeneration else { return }
            // Spotlight found nothing (it may be off): fall back to matching names from the index.
            if count == 0, NameIndex.shared.isReady, NameIndex.covers(root ?? URL(fileURLWithPath: "/")) {
                self.spotlight?.stop(); self.spotlight = nil
                self.searchGeneration += 1
                self.searchStatus = L10n.text("Spotlight found nothing. Showing name matches.")
                self.searchFromNameIndex(text, under: root, generation: self.searchGeneration)
                return
            }
            // No index, but a folder is small enough to walk: Spotlight may simply be off for this disk.
            if count == 0, let root {
                self.spotlight?.stop(); self.spotlight = nil
                self.searchGeneration += 1
                self.searchStatus = L10n.text("Spotlight found nothing. Showing name matches.")
                self.walkNames(text, under: root, generation: self.searchGeneration)
                return
            }
            self.isSearching = false
        }
        live.start(predicate: SearchPredicates.spotlight(for: text, nameOnly: searchNameOnly), scopeURL: root)
    }

    /// Matches names by reading the folder tree; contents are not searched.
    private func walkNames(_ text: String, under root: URL, generation: Int) {
        let hidden = showHiddenFiles
        walkTask = Task { [weak self] in
            await FolderWalk.run(root: root, text: text, showHidden: hidden, onMatches: { urls in
                Task { @MainActor in self?.addWalkMatches(urls, generation: generation) }
            }, onProgress: { visited in
                Task { @MainActor in
                    guard let self, generation == self.searchGeneration else { return }
                    self.searchStatus = L10n.format("Names only: %d items checked.", visited)
                }
            })
            guard let self, generation == self.searchGeneration else { return }
            self.isSearching = false
        }
    }

    private func searchFromNameIndex(_ text: String, under root: URL?, generation: Int) {
        let hidden = showHiddenFiles
        walkTask = Task { [weak self] in
            let paths = await NameIndex.shared.search(text, under: root, showHidden: hidden) ?? []
            guard !Task.isCancelled, let self, generation == self.searchGeneration else { return }
            self.applySpotlight(paths, generation: generation)
            self.isSearching = false
        }
    }

    /// The Spotlight query and file-by-file fallback behind a virtual place (a tag or Recents).
    private var virtualQuery: (predicate: NSPredicate, sortKey: String, ascending: Bool, accept: @Sendable (URL, URLResourceValues) -> Bool)? {
        if let name = activeTag?.name {
            // A tag has no relevance, so its files come by name.
            return (SearchPredicates.tag(name), NSMetadataItemFSNameKey, true,
                    { url, _ in TagStore.read(url).contains { $0.name == name } })
        }
        guard showsRecents else { return nil }
        // Recents builds its own list (`applyRecents`, `scanRecents`), so it needs no file test.
        return (SearchPredicates.recents(), NSMetadataItemLastUsedDateKey, false, { _, _ in false })
    }

    /// Recents: Shark's history merged with the newest of what Spotlight says was used, newest first.
    private func applyRecents(_ systemPaths: [String], generation: Int) {
        let top = Array(systemPaths.prefix(RecentItems.limit))
        Task { [weak self] in
            let paths = await Task.detached(priority: .userInitiated) {
                let system = top.compactMap { path in RecentItems.lastUsed(path).map { RecentItems.Entry(path: path, used: $0) } }
                return RecentItems.merge(RecentItems.existingHistory(), system)
            }.value
            guard let self, generation == self.searchGeneration else { return }
            self.applySpotlight(paths, generation: generation)
        }
    }

    /// Recents with Spotlight off: Shark's history plus the files in Desktop, Documents and Downloads
    /// read most recently. Folders come only from the history, since listing a folder updates its access date.
    private func scanRecents(generation: Int) {
        searchStatus = L10n.text("Spotlight found nothing. Showing Desktop, Documents and Downloads only.")
        let scan = Task.detached(priority: .userInitiated) {
            let files = WorkingFolderScan.scanDated { _, values in values.isDirectory != true }
                .prefix(RecentItems.limit).map { RecentItems.Entry(path: $0.url.path, used: $0.used) }
            return RecentItems.merge(RecentItems.existingHistory(), Array(files))
        }
        walkTask = Task { [weak self] in
            let paths = await withTaskCancellationHandler { await scan.value } onCancel: { scan.cancel() }
            guard !Task.isCancelled, let self, generation == self.searchGeneration else { return }
            self.applySpotlight(paths, generation: generation)
            self.isSearching = false
        }
    }

    /// Spotlight is off or has nothing: read Desktop, Documents and Downloads directly, off the main thread.
    private func scanWorkingFolders(accept: @escaping @Sendable (URL, URLResourceValues) -> Bool, generation: Int) {
        searchStatus = L10n.text("Spotlight found nothing. Showing Desktop, Documents and Downloads only.")
        let scan = Task.detached(priority: .userInitiated) {
            WorkingFolderScan.scan(accept: accept).map { FileSystemService.makeItem($0) }
        }
        walkTask = Task { [weak self] in
            let items = await withTaskCancellationHandler { await scan.value } onCancel: { scan.cancel() }
            guard !Task.isCancelled, let self, generation == self.searchGeneration else { return }
            self.searchResults = items
            self.isSearching = false
            self.refreshSortedItems()
        }
    }

    private func addWalkMatches(_ urls: [URL], generation: Int) {
        guard generation == searchGeneration else { return }
        searchResults += urls.map { FileSystemService.makeItem($0) }
        refreshSortedItems()
    }

    /// Converts new paths to rows off the main thread; rows already built are reused, so a stream of
    /// updates stays cheap. A newer query makes `generation` stale and the batch is dropped.
    private func applySpotlight(_ paths: [String], generation: Int) {
        let known = searchItemCache
        let hidden = showHiddenFiles
        applyTask?.cancel()
        applyTask = Task { [weak self] in
            let built = await Task.detached(priority: .userInitiated) {
                var fresh: [String: FileItem] = [:]
                var rows: [FileItem] = []
                rows.reserveCapacity(paths.count)
                for path in paths {
                    if let item = known[path] { rows.append(item); continue }
                    let item = FileSystemService.makeItem(URL(fileURLWithPath: path))
                    // Hidden here also means inside a dot folder (~/.cache, .git), not just the file itself.
                    if !hidden && (item.isHidden || path.contains("/.")) { continue }
                    fresh[path] = item
                    rows.append(item)
                }
                return (rows, fresh)
            }.value
            guard let self, generation == self.searchGeneration else { return }
            self.searchItemCache.merge(built.1) { _, new in new }
            // A newer batch is on its way (or done): keep the rows built here for it, but do not show them.
            guard !Task.isCancelled else { return }
            self.searchResults = built.0
            self.refreshSortedItems()
        }
    }

    // MARK: - Explorer Operations

    public func isCut(_ item: FileItem) -> Bool {
        FileClipboardService.shared.isCut(item.url)
    }

    public func cutSelected() {
        let urls = selectedItems.map(\.url)
        guard !urls.isEmpty else { return }
        FileClipboardService.shared.cut(urls)
    }

    public func copySelected() {
        let urls = selectedItems.map(\.url)
        guard !urls.isEmpty else { return }
        FileClipboardService.shared.copy(urls)
    }

    public func selectAll() {
        selectedItemIDs = Set(filteredAndSortedItems.map(\.id))
    }

    public func paste(into destination: URL? = nil) async {
        if destination == nil, isShowingSearchResults {
            operationError = L10n.text("Search results are not a folder. Close the search, or paste into a folder.")
            return
        }
        guard let (urls, mode) = FileClipboardService.shared.getPasteableURLs(), !urls.isEmpty else { return }
        let result = await transfer(urls, to: destination ?? currentURL, mode: mode == .cut ? .move : .copy,
                                    failureTitle: "Paste")
        // Keep the clipboard when the move was stopped or failed, so it can be retried.
        if mode == .cut, !result.stopped, result.error == nil { FileClipboardService.shared.clear() }
        await refreshAfterMutation()
    }

    /// Drops `urls` into `directory`. Like Finder, a drop moves within a volume and copies across
    /// volumes; ⌥ forces a copy and ⌘ forces a move.
    /// For drop handlers: starts the drop and says whether it does anything. A drop that changes
    /// nothing is declined, so AppKit slides the drag image back instead of dropping it in place.
    func acceptDrop(_ urls: [URL], into directory: URL) -> Bool {
        let modifiers = NSEvent.modifierFlags
        guard !FileDragSelection.changesNothing(urls, into: directory, copying: modifiers.contains(.option)),
              !FileDragSelection.dropsIntoItself(urls, into: directory) else { return false }
        Task { await drop(urls, into: directory, modifiers: modifiers) }
        return true
    }

    public func drop(_ urls: [URL], into directory: URL, modifiers: NSEvent.ModifierFlags) async {
        let urls = FileDragSelection.normalized(urls)
        guard !urls.isEmpty else { return }
        let mode = FileDragSelection.dropMode(urls, into: directory, option: modifiers.contains(.option),
                                              command: modifiers.contains(.command),
                                              sameVolume: FileOperationsService.isSameVolume)
        await transfer(urls, to: directory, mode: mode, failureTitle: mode == .copy ? "Copy" : "Move")
        await refreshAfterMutation()
    }

    /// Paste and drop share this: conflicts are put to the user, and whatever got done is one undo step.
    @discardableResult
    private func transfer(_ urls: [URL], to directory: URL, mode: TransferMode, failureTitle: String) async -> TransferResult {
#if Sparkle
        // Anything that touches a server goes through its own engine. Remote work stays out of Undo (UI-SPEC section 8).
        if !directory.isFileURL || urls.contains(where: { !$0.isFileURL }) {
            let result = await SFTPTransfers.shared.run(urls, to: directory, mode: mode, resolve: { [weak self] prompt in
                await self?.askCollision(prompt) ?? (.stop, false)
            }, refresh: { [weak self] in await self?.refreshAfterMutation() })
            if let error = result.error {
                operationError = L10n.format("%@ failed: %@", L10n.text(failureTitle), error.localizedDescription)
            }
            return result
        }
#endif
        var operation: TransferOperation?
        if mode == .copy {
            let title = urls.count == 1 ? L10n.format("Copying “%@”", L10n.literal(urls[0].lastPathComponent)) : L10n.format("Copying %d items", urls.count)
            operation = TransferOperation(control: TransferControl(title: title))
            transfers.append(operation!)
        }
        defer { if let operation { operation.finish(); transfers.removeAll { $0.id == operation.id } } }
        let result = await FileOperationsService.shared.transfer(items: urls, to: directory, mode: mode, resolve: { [weak self] prompt in
            await self?.askCollision(prompt) ?? (.stop, false)
        }, control: operation?.control)
        if let action = result.undoAction(for: mode) { FileUndoService.shared.record(action) }
        if let error = result.error {
            operationError = L10n.format("%@ failed: %@", L10n.text(failureTitle), error.localizedDescription)
        }
        return result
    }

    func askCollision(_ prompt: CollisionPrompt) async -> (choice: CollisionChoice, applyToAll: Bool) {
        // One transfer awaits each prompt, but a second transfer (paste, drop, extract) can start
        // while a sheet is up. Stop the displaced one instead of leaving it waiting forever.
        collisionAnswer?.resume(returning: (.stop, false))
        return await withCheckedContinuation { continuation in
            collisionAnswer = continuation
            pendingCollision = prompt
        }
    }

    /// Called by the conflict sheet. Closing the sheet any other way counts as Stop.
    public func answerCollision(_ choice: CollisionChoice, applyToAll: Bool = false) {
        guard let continuation = collisionAnswer else { return }
        collisionAnswer = nil
        pendingCollision = nil
        continuation.resume(returning: (choice, applyToAll))
    }

    public func duplicateSelected() async {
        let urls = selectedItems.map(\.url)
        guard !urls.isEmpty else { return }
        do {
            let created = try await FileOperationsService.shared.duplicate(items: urls)
            FileUndoService.shared.record(.create(urls: created, name: L10n.text("Duplicate")))
            await refreshAfterMutation()
            selectedItemIDs = Set(created.map(\.standardizedFileURL))
        } catch {
            operationError = L10n.format("Duplicate failed: %@", error.localizedDescription)
            await refreshAfterMutation()
        }
    }

    public func undo() async {
        guard FileUndoService.shared.canUndo else { return }
        do {
            try await FileUndoService.shared.undo()
        } catch {
            operationError = L10n.format("Undo failed: %@", error.localizedDescription)
        }
        await refreshAfterMutation()
    }

    public func redo() async {
        guard FileUndoService.shared.canRedo else { return }
        do {
            try await FileUndoService.shared.redo()
        } catch {
            operationError = L10n.format("Redo failed: %@", error.localizedDescription)
        }
        await refreshAfterMutation()
    }

    /// Only Icons and List draw an editor. Elsewhere rename mode would never end and would switch off
    /// keyboard navigation, so it is not entered.
    public func startRenaming(url: URL) {
        guard viewMode == .grid || viewMode == .details else { return }
        renamingItemURL = url
    }

    public func commitRename(url: URL, newName: String) async {
        guard !newName.isEmpty && newName != url.lastPathComponent else {
            renamingItemURL = nil
            return
        }
        var newName = newName
        let isFolder: Bool
        if url.isFileURL {
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            isFolder = (values?.isDirectory ?? false) && !(values?.isPackage ?? false)
        } else {
            // A server item has no resource values: its kind comes from the listing, which in List
            // includes the items of folders opened in place.
            let listed = items.first { $0.url == url } ?? filteredAndSortedItems.first { $0.url == url }
            isFolder = (listed?.isDirectory ?? false) && !(listed?.isPackage ?? false)
        }
        if let change = ExtensionChange.check(oldName: url.lastPathComponent, newName: newName, isFolder: isFolder) {
            switch askExtensionChange(change) {
            case .keep:
                newName = change.keepingName
                // Typing the stem alone ("report" for "report.txt") and keeping the extension changes nothing.
                if newName == url.lastPathComponent {
                    renamingItemURL = nil
                    return
                }
            case .use: break
            case .cancel:
                renamingItemURL = nil
                return
            }
        }
#if Sparkle
        if !url.isFileURL {
            await commitRemoteRename(url: url, newName: newName)
            return
        }
#endif
        do {
            let newURL = try await FileOperationsService.shared.rename(item: url, to: newName)
            if newURL != url { FileUndoService.shared.record(.rename(original: url, current: newURL)) }
            renamingItemURL = nil
            await refreshAfterMutation()
            selectedItemIDs = [newURL]
            selectionAnchorID = newURL
        } catch {
            self.operationError = L10n.format("Rename failed: %@", error.localizedDescription)
            renamingItemURL = nil
        }
    }

    /// Asks, then deletes the selected server items for good: the server has no Trash and Undo cannot reach it.
    /// `confirm` takes the title and body and answers true for Delete; it is the test seam.
    func deleteSelectedPermanently(confirm: ((String, String) -> Bool)? = nil) async {
#if Sparkle
        guard isRemote else { return }
        let items = selectedItems
        guard !items.isEmpty else { return }
        let text = RemoteDeleteConfirmation.text(for: items)
        guard (confirm ?? Self.presentDeleteAlert)(text.title, text.body) else { return }
        do {
            for item in items {
                guard let location = SFTPLocation(url: item.url) else { continue }
                // A link is `rm`'d like a file: only a real folder is walked (T-23-28).
                try await SFTPService.shared.remove(location, isDirectory: item.isDirectory && !item.isSymlink)
            }
        } catch {
            operationError = L10n.format("%@ failed: %@", L10n.text("Delete"), RemoteFailure.transferReason(error))
        }
        selectedItemIDs.removeAll()
        await refreshAfterMutation()
#endif
    }

#if Sparkle
    /// Renames on the server. A server change is never added to Undo (UI-SPEC section 8).
    private func commitRemoteRename(url: URL, newName: String) async {
        renamingItemURL = nil
        do {
            try FileOperationsService.validateName(newName)
            guard let from = SFTPLocation(url: url), let parent = from.parent else { throw SFTPError.invalidLocation }
            // `rename` refuses a taken name from a fresh listing. An exact match: a case-only change ("foo" to "Foo")
            // is fine unless "Foo" really exists.
            let to = parent.appending(newName)
            try await SFTPService.shared.rename(from, to: to)
            folderViews?.move(from: url, to: to.url)
            await refreshAfterMutation()
            selectedItemIDs = [to.url]
            selectionAnchorID = to.url
        } catch let error as FileOperationError {
            operationError = L10n.format("Rename failed: %@", error.localizedDescription)
        } catch {
            operationError = L10n.format("Rename failed: %@", RemoteFailure.transferReason(error))
        }
    }

    /// New Folder on the server this pane shows. A taken name gets " 1", " 2" like on the Mac. No undo.
    func createRemoteFolder(named name: String) async throws -> URL {
        try FileOperationsService.validateName(name)
        guard var parent = SFTPLocation(url: currentURL) else { throw SFTPError.invalidLocation }
        if parent.isHome { parent.path = try await SFTPService.shared.homePath(parent.server) }
        let taken = Set(try await SFTPService.shared.list(parent.url, showHidden: true).map(\.name))
        var free = name
        var counter = 1
        while taken.contains(free) {
            free = "\(name) \(counter)"
            counter += 1
        }
        let folder = parent.appending(free)
        try await SFTPService.shared.makeDirectory(folder)
        return folder.url
    }

    /// Warning style with Cancel first, so it is the default (Return) and answers Esc; Delete is never the default.
    private static func presentDeleteAlert(title: String, body: String) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = body
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.addButton(withTitle: L10n.text("Delete")).hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn
    }
#endif

    private enum ExtensionAnswer { case keep, use, cancel }

    private func askExtensionChange(_ change: ExtensionChange) -> ExtensionAnswer {
        let alert = NSAlert()
        alert.alertStyle = .warning
        if change.isRemoval {
            alert.messageText = L10n.text("Remove the file extension?")
            alert.informativeText = L10n.format("Removing “.%@” may make the file open in a different app or not open at all.", L10n.literal(change.oldExtension))
        } else {
            alert.messageText = L10n.text("Change the file extension?")
            alert.informativeText = L10n.format("Changing “.%@” to “.%@” may make the file open in a different app or not open at all.", L10n.literal(change.oldExtension), L10n.literal(change.newExtension))
        }
        alert.addButton(withTitle: L10n.format("Keep “.%@”", L10n.literal(change.oldExtension)))
        alert.addButton(withTitle: change.isRemoval ? L10n.text("Use No Extension") : L10n.format("Use “.%@”", L10n.literal(change.newExtension)))
        alert.addButton(withTitle: L10n.text("Cancel"))
        switch alert.runModal() {
        case .alertFirstButtonReturn: return .keep
        case .alertSecondButtonReturn: return .use
        default: return .cancel
        }
    }

    public func cancelRenaming() {
        renamingItemURL = nil
    }

    /// Extracts each archive beside itself (`intoFolder`: always into a folder named after it),
    /// asking for a password when one is needed and again when it is wrong.
    public func extract(_ urls: [URL], intoFolder: Bool = false) async {
        guard cancelActiveOperation == nil else { return }
        let archives = urls.filter(ArchiveExtractor.isArchive)
        guard !archives.isEmpty else { return }
        var created: [URL] = []
        defer {
            activeOperationTitle = nil
            cancelActiveOperation = nil
        }
        archiveLoop: for archive in archives {
            activeOperationTitle = L10n.format("Extracting “%@”…", L10n.literal(archive.lastPathComponent))
            var password: String? = nil
            while true {
                let task = Task { [password] in
                    try await ArchiveExtractor.extract(archive, password: password, intoFolder: intoFolder) { [weak self] prompt in
                        await self?.askCollision(prompt) ?? (.stop, false)
                    }
                }
                cancelActiveOperation = { task.cancel() }
                do {
                    let result = try await task.value
                    if let action = result.undoAction(for: .move) { FileUndoService.shared.record(action) }
                    for case .create(let urls, _) in result.actions { created += urls }
                    if let error = result.error {
                        operationError = L10n.format("%@ failed: %@", L10n.text("Extract"), error.localizedDescription)
                    }
                    if result.stopped || result.error != nil { break archiveLoop }
                    continue archiveLoop
                } catch is CancellationError {
                    break archiveLoop
                } catch let error as ArchiveError where error.isPasswordProblem {
                    guard let entered = ArchivePasswordPrompt.ask(error.localizedDescription) else { break archiveLoop }
                    password = entered
                } catch let error as ArchiveError where error.offersArchiveUtility {
                    archiveFallback = ArchiveFallback(archive: archive, message: error.localizedDescription)
                    break archiveLoop
                } catch {
                    operationError = error.localizedDescription
                    break archiveLoop
                }
            }
        }
        await refreshAfterMutation()
        if !created.isEmpty { selectedItemIDs = Set(created.map(\.standardizedFileURL)) }
    }

    /// Compresses `urls` beside them: with `options` through bsdtar (any format, level, password),
    /// without as a plain ZIP made by ditto, like Finder's Compress. Selects what it made; one undo step.
    public func compress(_ urls: [URL], options: CompressionOptions? = nil) async {
        guard cancelActiveOperation == nil, !urls.isEmpty else { return }
        activeOperationTitle = L10n.text("Compressing...")
        activeOperationProgress = 0.5
        let task = Task {
            if let options { return try await ArchiveCompressor.compress(urls, options: options) }
            return [try await FileOperationsService.shared.compress(items: urls)]
        }
        cancelActiveOperation = { task.cancel() }
        defer {
            activeOperationTitle = nil
            activeOperationProgress = nil
            cancelActiveOperation = nil
        }
        do {
            let archives = try await task.value
            FileUndoService.shared.record(.create(urls: archives, name: L10n.text("Compress")))
            await refreshAfterMutation()
            selectedItemIDs = Set(archives)
        } catch is CancellationError {
            await refreshAfterMutation()
        } catch {
            self.operationError = L10n.format("Compress failed: %@", error.localizedDescription)
        }
    }

    // MARK: - iCloud

    public func downloadCloudItems(_ urls: [URL]) async {
        do { try CloudService.download(urls) } catch {
            // Nothing is downloading, so there is nothing to wait for.
            operationError = L10n.format("%@ failed: %@", L10n.text("Download Now"), error.localizedDescription)
            await reloadCurrentDirectory()
            return
        }
        await refreshWhileDownloading(urls)
    }

    public func removeCloudDownloads(_ urls: [URL]) async {
        do { try CloudService.removeDownload(urls) } catch {
            operationError = L10n.format("%@ failed: %@", L10n.text("Remove Download"), error.localizedDescription)
        }
        await refreshAfterMutation()
    }

    /// Reloads while items are still arriving so the badges settle without a manual refresh.
    /// Stops when the user leaves the folder or asks for another download, so loops never pile up.
    private func refreshWhileDownloading(_ urls: [URL]) async {
        let id = UUID()
        downloadRefreshID = id
        let folder = currentURL
        for _ in 0..<150 {
            guard downloadRefreshID == id, currentURL == folder, !Task.isCancelled else { return }
            await reloadCurrentDirectory()
            let pending = urls.contains { [.cloudOnly, .downloading].contains(CloudState.read($0).state) }
            if !pending { return }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    /// Opening a cloud-only file asks iCloud for it first. Returns true once it can be opened.
    public func ensureDownloaded(_ url: URL) async -> Bool {
        guard CloudState.read(url).state == .cloudOnly else { return true }
        guard cancelActiveOperation == nil else {
            operationError = L10n.text("Another operation is still running. Wait for it or stop it, then try again.")
            return false
        }
        activeOperationTitle = L10n.format("Downloading “%@” from iCloud…", L10n.literal(url.lastPathComponent))
        defer { activeOperationTitle = nil; cancelActiveOperation = nil }
        let task = Task { try await CloudService.waitUntilDownloaded(url) }
        cancelActiveOperation = { task.cancel() }
        do {
            try CloudService.download([url])
            try await task.value
            return true
        } catch is CancellationError {
            return false
        } catch {
            task.cancel()
            operationError = L10n.format("“%@” couldn’t be downloaded: %@", L10n.literal(url.lastPathComponent), error.localizedDescription)
            return false
        }
    }

    // MARK: - Trash recovery

    public var isTrashFolder: Bool { TrashLocation.isTrash(currentURL) }

    /// Put Back is offered only for items Shark itself moved to the Trash.
    public func canPutBack(_ urls: [URL]) -> Bool {
        !urls.isEmpty && urls.allSatisfy { TrashRecordStore.shared.original(forTrashed: $0) != nil }
    }

    public func putBack(_ urls: [URL]) async {
        let result = await FileOperationsService.shared.putBack(items: urls) { [weak self] prompt in
            await self?.askCollision(prompt) ?? (.stop, false)
        }
        if let action = result.transfer.undoAction(for: .move) { FileUndoService.shared.record(action) }
        if let error = result.transfer.error {
            operationError = L10n.format("%@ failed: %@", L10n.text("Put Back"), error.localizedDescription)
        } else if let first = result.skipped.first {
            operationError = L10n.format("“%@” stayed in the Trash. %@", L10n.literal(first.url.lastPathComponent), first.reason)
        }
        selectedItemIDs.removeAll()
        await refreshAfterMutation()
    }

    /// Confirms, then empties the Trash: through Finder in the direct download, directly in the App Store build.
    /// Emptying cannot be undone.
    public func emptyTrash() async {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.text("Empty the Trash?")
        alert.informativeText = TrashEmptier.usesFinder
            ? L10n.text("All items in the Trash will be deleted permanently. This can’t be undone. Shark asks Finder to do it.")
            : L10n.text("All items in the Trash will be deleted permanently. This can’t be undone.")
        alert.addButton(withTitle: L10n.text("Empty Trash"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        await runEmptyTrash()
        await refreshAfterMutation()
    }

    private func runEmptyTrash() async {
        switch await TrashEmptier.empty() {
        case .done:
            FileUndoService.shared.clear()  // what was in the Trash can no longer be restored
            TrashRecordStore.shared.prune(trashFolder: TrashLocation.userTrash)
        case .notAllowed where TrashEmptier.usesFinder:
            let denied = NSAlert()
            denied.messageText = L10n.text("Shark isn’t allowed to control Finder")
            denied.informativeText = L10n.text("Allow Shark under System Settings › Privacy & Security › Automation to empty the Trash from Shark. You can also empty it in Finder.")
            denied.addButton(withTitle: L10n.text("Show Trash in Finder"))
            denied.addButton(withTitle: L10n.text("Cancel"))
            if denied.runModal() == .alertFirstButtonReturn { Self.showTrashInFinder() }
        case .notAllowed:
            // App Store build: the sandbox keeps the Trash out of reach until the user grants Shark that folder.
            let denied = NSAlert()
            denied.messageText = L10n.text("Shark can’t read the Trash yet")
            denied.informativeText = L10n.text("macOS keeps the Trash private. Choose Grant Access… and confirm the Trash folder, or use the Trash in Finder.")
            denied.addButton(withTitle: L10n.text("Grant Access..."))
            denied.addButton(withTitle: L10n.text("Show Trash in Finder"))
            denied.addButton(withTitle: L10n.text("Cancel"))
            switch denied.runModal() {
            case .alertFirstButtonReturn:
                // The user already confirmed emptying; access is what was missing, so carry on once it is granted.
                if await SecurityScopedBookmarkManager.shared.promptUserForAccess(to: TrashLocation.userTrash) {
                    await runEmptyTrash()
                }
            case .alertSecondButtonReturn:
                Self.showTrashInFinder()
            default:
                break
            }
        case .failed(let message):
            operationError = L10n.format("%@ failed: %@", L10n.text("Empty Trash"), message)
        }
    }

    public static func showTrashInFinder() {
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: TrashLocation.userTrash.path)
    }

    public func trashSelected() async {
        // A server item has no Trash: an sftp URL must never reach FileOperationsService.trash (T-23-21).
        guard !isRemote else { return }
        let urls = selectedItems.map(\.url)
        guard !urls.isEmpty else { return }
        do {
            let restorations = try await FileOperationsService.shared.trash(items: urls)
            FileUndoService.shared.record(.trash(restorations: restorations))
            selectedItemIDs.removeAll()
        } catch {
            self.operationError = L10n.format("Move to Trash failed: %@", error.localizedDescription)
        }
        await refreshAfterMutation()
    }

    // MARK: - Selection (Windows Explorer style)

    /// Applies a click: ⌘ toggles the item, ⇧ selects the run from the anchor to it in display order
    /// (⌘⇧ adds that run to the selection), a plain click selects only it.
    public func click(_ item: FileItem, command: Bool, shift: Bool) {
        if shift, let to = visibleIndices[item.id], focusIndex() != nil {
            let previous = selectedItemIDs
            extendSelection(to: to)
            if command { selectedItemIDs.formUnion(previous) }
        } else if command {
            if selectedItemIDs.contains(item.id) {
                selectedItemIDs.remove(item.id)
            } else {
                selectedItemIDs.insert(item.id)
            }
            selectionAnchorID = item.id
            selectionLeadID = item.id
            scrollToURL = item.id
        } else {
            selectOnly(item)
        }
    }

    /// The anchor when it is still selected, otherwise the first selected item in display order.
    private func focusIndex() -> Int? {
        if let anchor = selectionAnchorID, selectedItemIDs.contains(anchor), let index = visibleIndices[anchor] {
            return index
        }
        return selectedItemIDs.compactMap { visibleIndices[$0] }.min()
    }

    /// The item the keyboard cursor is on: the lead of a Shift range, otherwise the anchor.
    private func leadIndex() -> Int? {
        if let lead = selectionLeadID, selectedItemIDs.contains(lead), let index = visibleIndices[lead] {
            return index
        }
        return focusIndex()
    }

    private func selectOnly(_ item: FileItem) {
        // Unchanged values aren't written: every write notifies the views that read them.
        if selectedItemIDs != [item.id] { selectedItemIDs = [item.id] }
        if selectionAnchorID != item.id { selectionAnchorID = item.id }
        if selectionLeadID != item.id { selectionLeadID = item.id }
        if scrollToURL != item.id { scrollToURL = item.id }
    }

    /// Display position of `url` in `filteredAndSortedItems`, without a linear search.
    public func visibleIndex(of url: URL) -> Int? { visibleIndices[url] }

    /// Selects every item between the anchor and `lead` in display order (Windows Explorer: a run, never a rectangle).
    private func extendSelection(to lead: Int) {
        let items = filteredAndSortedItems
        guard let anchor = focusIndex() else {
            selectOnly(items[lead])
            return
        }
        selectionAnchorID = items[anchor].id
        selectedItemIDs = Set(items[min(anchor, lead)...max(anchor, lead)].map(\.id))
        selectionLeadID = items[lead].id
        scrollToURL = items[lead].id
    }

    /// Moves the cursor `delta` items in display order; with no selection, selects the first item.
    /// Past the start it stays put, past the end it stops on the last item.
    private func moveSelection(by delta: Int, extendingSelection: Bool) {
        moveSelection(extendingSelection: extendingSelection) { current, count in
            let target = current + delta
            return target < 0 ? current : min(target, count - 1)
        }
    }

    private func moveSelection(extendingSelection: Bool, target: (_ current: Int, _ count: Int) -> Int) {
        let items = filteredAndSortedItems
        guard !items.isEmpty else { return }
        guard let current = leadIndex() else {
            selectOnly(items[0])
            return
        }
        let lead = target(current, items.count)
        if extendingSelection {
            extendSelection(to: lead)
        } else {
            selectOnly(items[lead])
        }
    }

    private var rowLength: Int { viewMode == .grid ? max(1, gridColumnCount) : 1 }

    public func selectPreviousItem(extendingSelection: Bool = false) {
        moveSelection(by: -1, extendingSelection: extendingSelection)
    }

    public func selectNextItem(extendingSelection: Bool = false) {
        moveSelection(by: 1, extendingSelection: extendingSelection)
    }

    public func selectAboveItem(approximateColumns: Int? = nil, extendingSelection: Bool = false) {
        moveVertically(down: false, approximateColumns: approximateColumns, extendingSelection: extendingSelection)
    }

    public func selectBelowItem(approximateColumns: Int? = nil, extendingSelection: Bool = false) {
        moveVertically(down: true, approximateColumns: approximateColumns, extendingSelection: extendingSelection)
    }

    private func moveVertically(down: Bool, approximateColumns: Int?, extendingSelection: Bool) {
        if viewMode == .mosaic, approximateColumns == nil, !mosaicRows.isEmpty {
            let rows = mosaicRows
            moveSelection(extendingSelection: extendingSelection) { current, _ in
                MosaicLayout.verticalTarget(from: current, down: down, rows: rows)
            }
            return
        }
        guard approximateColumns == nil, viewMode == .grid, !itemGroups.isEmpty else {
            let step = max(1, approximateColumns ?? rowLength)
            moveSelection(by: down ? step : -step, extendingSelection: extendingSelection)
            return
        }
        let groups = itemGroups.map { $0.items.count }
        moveSelection(extendingSelection: extendingSelection) { current, count in
            GridNavigation.verticalTarget(from: current, down: down, columns: gridColumnCount, itemCount: count, groups: groups)
        }
    }

    public func selectFirstItem(extendingSelection: Bool = false) {
        guard let first = filteredAndSortedItems.first else { return }
        if extendingSelection { extendSelection(to: 0) } else { selectOnly(first) }
    }

    public func selectLastItem(extendingSelection: Bool = false) {
        guard let last = filteredAndSortedItems.last else { return }
        if extendingSelection { extendSelection(to: filteredAndSortedItems.count - 1) } else { selectOnly(last) }
    }
}

/// What the alert for an unreadable archive needs.
public struct ArchiveFallback: Identifiable, Sendable {
    public let id = UUID()
    public let archive: URL
    public let message: String
}

#if Sparkle
/// The wording of the permanent-delete alert (UI-SPEC section 10). Pure, so it can be tested.
enum RemoteDeleteConfirmation {
    static func text(for items: [FileItem]) -> (title: String, body: String) {
        if items.count == 1, let item = items.first {
            let title = L10n.format("Delete “%@” permanently?", L10n.literal(item.name))
            // A link is deleted as a file, never walked.
            let isFolder = item.isDirectory && !item.isSymlink
            return (title, L10n.text(isFolder
                ? "The folder and everything in it will be deleted from the server right away. The server has no Trash, so this can’t be undone."
                : "It will be deleted from the server right away. The server has no Trash, so this can’t be undone."))
        }
        return (L10n.format("Delete %d items permanently?", items.count),
                L10n.text("They will be deleted from the server right away. The server has no Trash, so this can’t be undone."))
    }
}
#endif
