import XCTest
@testable import Shark

@MainActor
final class NavigationStateTests: XCTestCase {
    var state: NavigationState!
    let homeURL = FileManager.default.homeDirectoryForCurrentUser

    override func setUp() async throws {
        state = NavigationState(initialURL: homeURL)
    }

    func testASecondCollisionPromptStopsTheFirstInsteadOfHangingIt() async {
        func prompt(_ name: String) -> CollisionPrompt {
            let url = homeURL.appendingPathComponent(name)
            return CollisionPrompt(incoming: .describing(url), existing: .describing(url), purpose: .move, canMerge: false, mayRepeat: false)
        }
        let first = Task { await state.askCollision(prompt("one")) }
        while state.pendingCollision == nil { await Task.yield() }
        let second = Task { await state.askCollision(prompt("two")) }
        let firstAnswer = await first.value
        XCTAssertEqual(firstAnswer.choice, .stop)
        while state.pendingCollision?.incoming.name != "two" { await Task.yield() }
        state.answerCollision(.skip)
        let secondAnswer = await second.value
        XCTAssertEqual(secondAnswer.choice, .skip)
    }

    func testInitialState() {
        XCTAssertEqual(state.currentURL.path, homeURL.standardizedFileURL.path)
        XCTAssertFalse(state.canGoBack)
        XCTAssertFalse(state.canGoForward)
    }

    func testNavigationHistory() {
        let docs = homeURL.appendingPathComponent("Documents")
        let downloads = homeURL.appendingPathComponent("Downloads")

        state.navigateTo(docs)
        XCTAssertTrue(state.canGoBack)
        XCTAssertFalse(state.canGoForward)
        XCTAssertEqual(state.currentURL.path, docs.standardizedFileURL.path)

        state.navigateTo(downloads)
        XCTAssertEqual(state.backStack.count, 2)

        state.goBack()
        XCTAssertEqual(state.currentURL.path, docs.standardizedFileURL.path)
        XCTAssertTrue(state.canGoForward)

        state.goForward()
        XCTAssertEqual(state.currentURL.path, downloads.standardizedFileURL.path)
    }

    func testGoUp() {
        let docs = homeURL.appendingPathComponent("Documents")
        state.navigateTo(docs)

        state.goUp()
        XCTAssertEqual(state.currentURL.path, homeURL.standardizedFileURL.path)
    }

    func testFiltering() {
        let item1 = FileItem(url: URL(fileURLWithPath: "/test/fileA.swift"), name: "fileA.swift", isDirectory: false)
        let item2 = FileItem(url: URL(fileURLWithPath: "/test/fileB.txt"), name: "fileB.txt", isDirectory: false)
        let item3 = FileItem(url: URL(fileURLWithPath: "/test/FolderC"), name: "FolderC", isDirectory: true)

        state.items = [item1, item2, item3]
        XCTAssertEqual(state.filteredAndSortedItems.count, 3)

        state.searchScope = .folder
        state.filterText = "swift"
        XCTAssertEqual(state.filteredAndSortedItems.count, 1)
        XCTAssertEqual(state.filteredAndSortedItems.first?.name, "fileA.swift")

        state.filterText = "Folder"
        XCTAssertEqual(state.filteredAndSortedItems.count, 1)
        XCTAssertEqual(state.filteredAndSortedItems.first?.name, "FolderC")
    }
    func testArrowKeyNavigation() {
        let state = NavigationState()
        let items = (0..<8).map { i in
            FileItem(url: URL(fileURLWithPath: "/test/item\(i)"), name: "item\(i)", isDirectory: false)
        }
        state.items = items
        state.viewMode = .grid
        state.gridColumnCount = 4

        XCTAssertTrue(state.selectedItemIDs.isEmpty)
        state.selectNextItem()
        XCTAssertEqual(state.selectedItemIDs.first, items[0].id)

        // Right arrow moves to item 1
        state.selectNextItem()
        XCTAssertEqual(state.selectedItemIDs.first, items[1].id)

        // Down arrow moves 1 row down (col count 4: index 1 + 4 = 5)
        state.selectBelowItem()
        XCTAssertEqual(state.selectedItemIDs.first, items[5].id)

        // Up arrow moves 1 row up (index 5 - 4 = 1)
        state.selectAboveItem()
        XCTAssertEqual(state.selectedItemIDs.first, items[1].id)

        // Left arrow moves to item 0
        state.selectPreviousItem()
        XCTAssertEqual(state.selectedItemIDs.first, items[0].id)

        // Moving up from top row stays at item 0 (does not loop or crash)
        state.selectAboveItem()
        XCTAssertEqual(state.selectedItemIDs.first, items[0].id)
    }

    func testShiftArrow1DDetailsSelection() {
        let state = NavigationState()
        let items = (0..<8).map { i in
            FileItem(url: URL(fileURLWithPath: "/test/item\(i)"), name: "item\(i)", isDirectory: false)
        }
        state.items = items
        state.viewMode = .details // 1D list view

        // Select item 2 as starting anchor
        state.click(items[2], command: false, shift: false)
        XCTAssertEqual(state.selectedItemIDs, [items[2].id])
        XCTAssertEqual(state.selectionLeadID, items[2].url)

        // Shift + Next (Right/Down in 1D): range 2...3
        state.selectNextItem(extendingSelection: true)
        XCTAssertEqual(state.selectedItemIDs, [items[2].id, items[3].id])
        XCTAssertEqual(state.selectionLeadID, items[3].url)

        // Shift + Next again: range 2...4
        state.selectNextItem(extendingSelection: true)
        XCTAssertEqual(state.selectedItemIDs, [items[2].id, items[3].id, items[4].id])
        XCTAssertEqual(state.selectionLeadID, items[4].url)

        // Shift + Previous: contracts back to range 2...3
        state.selectPreviousItem(extendingSelection: true)
        XCTAssertEqual(state.selectedItemIDs, [items[2].id, items[3].id])
        XCTAssertEqual(state.selectionLeadID, items[3].url)

        // Shift + Previous again: contracts back to range 2...2 (just item 2)
        state.selectPreviousItem(extendingSelection: true)
        XCTAssertEqual(state.selectedItemIDs, [items[2].id])
        XCTAssertEqual(state.selectionLeadID, items[2].url)

        // Shift + Previous across anchor: range 1...2
        state.selectPreviousItem(extendingSelection: true)
        XCTAssertEqual(state.selectedItemIDs, [items[1].id, items[2].id])
        XCTAssertEqual(state.selectionLeadID, items[1].url)
    }

    private func gridState(count: Int, columns: Int) -> (NavigationState, [FileItem]) {
        let state = NavigationState()
        let items = (0..<count).map { i in
            FileItem(url: URL(fileURLWithPath: "/test/item\(i)"), name: "item\(i)", isDirectory: false)
        }
        state.items = items
        state.viewMode = .grid
        state.gridColumnCount = columns
        return (state, items)
    }

    private func ids(_ items: [FileItem], _ range: ClosedRange<Int>) -> Set<URL> {
        Set(items[range].map(\.id))
    }

    /// Windows Explorer selects a run in reading order, never a rectangle, even in icon view.
    func testShiftArrowInGridSelectsRunInReadingOrder() {
        let (state, items) = gridState(count: 12, columns: 4)
        state.click(items[1], command: false, shift: false)

        state.selectBelowItem(extendingSelection: true)
        XCTAssertEqual(state.selectionLeadID, items[5].id)
        XCTAssertEqual(state.selectedItemIDs, ids(items, 1...5))

        state.selectNextItem(extendingSelection: true)
        XCTAssertEqual(state.selectedItemIDs, ids(items, 1...6))

        state.selectAboveItem(extendingSelection: true)
        XCTAssertEqual(state.selectionLeadID, items[2].id)
        XCTAssertEqual(state.selectedItemIDs, ids(items, 1...2))

        state.selectPreviousItem(extendingSelection: true)
        state.selectPreviousItem(extendingSelection: true)
        XCTAssertEqual(state.selectionLeadID, items[0].id)
        XCTAssertEqual(state.selectedItemIDs, ids(items, 0...1))
    }

    func testShiftDownOnShortLastRowStopsAtLastItem() {
        let (state, items) = gridState(count: 23, columns: 5)
        state.click(items[12], command: false, shift: false)

        state.selectBelowItem(extendingSelection: true)
        XCTAssertEqual(state.selectedItemIDs, ids(items, 12...17))
        XCTAssertEqual(state.scrollToURL, items[17].id)

        state.selectBelowItem(extendingSelection: true)
        XCTAssertEqual(state.selectionLeadID, items[22].id)
        XCTAssertEqual(state.selectedItemIDs, ids(items, 12...22))

        state.selectBelowItem(extendingSelection: true)
        XCTAssertEqual(state.selectedItemIDs, ids(items, 12...22))
    }

    func testShiftClickInGridSelectsRunAndKeepsAnchor() {
        let (state, items) = gridState(count: 12, columns: 4)
        state.click(items[2], command: false, shift: false)

        state.click(items[9], command: false, shift: true)
        XCTAssertEqual(state.selectedItemIDs, ids(items, 2...9))

        // A second Shift-click re-pivots on the same anchor rather than growing the old range.
        state.click(items[0], command: false, shift: true)
        XCTAssertEqual(state.selectedItemIDs, ids(items, 0...2))
    }

    func testCommandShiftClickAddsRunToSelection() {
        let (state, items) = gridState(count: 12, columns: 4)
        state.click(items[0], command: false, shift: false)
        state.click(items[8], command: true, shift: false)

        state.click(items[10], command: true, shift: true)
        XCTAssertEqual(state.selectedItemIDs, ids(items, 0...0).union(ids(items, 8...10)))
    }

    func testPlainArrowAfterShiftRangeMovesFromLead() {
        let (state, items) = gridState(count: 12, columns: 4)
        state.click(items[1], command: false, shift: false)
        state.selectNextItem(extendingSelection: true)
        state.selectNextItem(extendingSelection: true)

        state.selectNextItem()
        XCTAssertEqual(state.selectedItemIDs, [items[4].id])
    }

    /// Columns and Gallery draw no rename editor; entering rename mode there would switch off the keyboard for good.
    func testRenameModeOnlyStartsWhereAnEditorExists() {
        let (state, items) = gridState(count: 2, columns: 2)
        for mode in [ViewMode.compact, .gallery] {
            state.viewMode = mode
            state.startRenaming(url: items[0].url)
            XCTAssertNil(state.renamingItemURL, "\(mode)")
        }
        for mode in [ViewMode.grid, .details] {
            state.viewMode = mode
            state.startRenaming(url: items[0].url)
            XCTAssertEqual(state.renamingItemURL, items[0].url, "\(mode)")
            state.cancelRenaming()
        }
    }

    func testAirDropPageTakesTheSelectionAndLeavesNothingSelectedBehindIt() {
        let a = homeURL.appendingPathComponent("a.txt"), b = homeURL.appendingPathComponent("b.txt")
        state.items = [FileItem(url: a, name: "a.txt", isDirectory: false, fileSize: 1),
                       FileItem(url: b, name: "b.txt", isDirectory: false, fileSize: 1)]
        state.selectedItemIDs = [a]
        state.showAirDrop()
        XCTAssertTrue(state.showsAirDrop)
        XCTAssertEqual(state.airDropCandidates, [a])
        XCTAssertTrue(state.selectedItemIDs.isEmpty, "menu commands must not act on files the page hides")
        XCTAssertEqual(state.locationTitle, "AirDrop")
        state.goBack()
        XCTAssertFalse(state.showsAirDrop)
        XCTAssertEqual(state.currentURL, homeURL.standardizedFileURL)
        XCTAssertTrue(state.airDropCandidates.isEmpty)

        state.showAirDrop()
        state.showRecents()
        XCTAssertFalse(state.showsAirDrop)
        state.showAirDrop()
        state.navigateTo(homeURL.appendingPathComponent("Documents"))
        XCTAssertFalse(state.showsAirDrop)
    }

    func testAirDropReceivingNamesTheThreeModes() {
        XCTAssertEqual(AirDropReceiving.label(forMode: "Off"), "No One")
        XCTAssertEqual(AirDropReceiving.label(forMode: "Contacts Only"), "Contacts Only")
        XCTAssertEqual(AirDropReceiving.label(forMode: "Everyone"), "Everyone")
        XCTAssertNil(AirDropReceiving.label(forMode: nil))
    }

    #if Sparkle
    private let wwwServer = SFTPServer(user: "alice", host: "example.com", port: nil)

    private func remotePane(_ path: String = "/var/www") -> NavigationState {
        NavigationState(initialURL: SFTPLocation(server: wwwServer, path: path).url, readDirectory: { _, _ in [] })
    }

    private func resolve(_ text: String, home: String? = nil) -> SFTPLocation? {
        RemotePathInput.resolve(text, from: SFTPLocation(server: wwwServer, path: "/var/www"), home: home)
    }

    func testRemoteInputResolvesAbsoluteRelativeAndDotDot() {
        XCTAssertEqual(resolve("/etc")?.path, "/etc")
        XCTAssertEqual(resolve("/etc")?.server, wwwServer)
        XCTAssertEqual(resolve("logs")?.path, "/var/www/logs")
        XCTAssertEqual(resolve("../tmp")?.path, "/var/tmp")
        XCTAssertEqual(resolve("./a/../b")?.path, "/var/www/b")
        XCTAssertEqual(resolve("../../../../..")?.path, "/")
        XCTAssertEqual(resolve("  /etc/  ")?.path, "/etc")
    }

    func testRemoteInputTildeIsRelativeToTheServersHome() {
        XCTAssertEqual(resolve("~", home: "/home/alice")?.path, "/home/alice")
        XCTAssertEqual(resolve("~/x", home: "/home/alice")?.path, "/home/alice/x")
        XCTAssertEqual(resolve("~/x/../y", home: "/home/alice")?.path, "/home/alice/y")
        XCTAssertEqual(resolve("alice@example.com:~/x", home: "/home/alice")?.path, "/home/alice/x")
        // Without a known home, `~` is the home location (the pane resolves it) and `~/x` cannot be placed.
        XCTAssertEqual(resolve("~")?.isHome, true)
        XCTAssertNil(resolve("~/x"))
        XCTAssertTrue(RemotePathInput.needsHome("~"))
        XCTAssertTrue(RemotePathInput.needsHome("~/x"))
        XCTAssertFalse(RemotePathInput.needsHome("/x"))
    }

    func testRemoteInputAcceptsAddressesAndTheDisplayedForm() {
        XCTAssertEqual(resolve("alice@example.com:/srv")?.path, "/srv")
        XCTAssertEqual(resolve("alice@example.com:/srv")?.server, wwwServer)
        let other = resolve("sftp://bob@other.org/data")
        XCTAssertEqual(other?.server, SFTPServer(user: "bob", host: "other.org", port: nil))
        XCTAssertEqual(other?.path, "/data")
        XCTAssertEqual(resolve("sftp://bob@other.org")?.isHome, true)
        // What ⌘L shows for a server on another port comes back as the same server.
        let shown = SFTPLocation(server: SFTPServer(user: "alice", host: "example.com", port: 2222), path: "/var/www")
        XCTAssertEqual(resolve(shown.displayPath), shown)
        XCTAssertEqual(RemotePathInput.resolve(shown.displayPath, from: shown), shown)
    }

    func testRemoteInputRejectsControlCharactersAndOptionLikeHosts() {
        XCTAssertNil(resolve("/etc\nrm -rf /"))
        XCTAssertNil(resolve("/etc\r"))
        XCTAssertNil(resolve("/a\0b"))
        XCTAssertNil(resolve(""))
        XCTAssertNil(resolve("   "))
        XCTAssertNil(resolve("-oProxyCommand=x@h:/p"))
        XCTAssertNil(resolve("sftp://-oProxyCommand=x/p"))
    }

    func testCommittingRemoteInputNavigatesThisPane() async {
        let pane = remotePane()
        await pane.commitRemotePathInput("/etc")
        XCTAssertEqual(SFTPLocation(url: pane.currentURL)?.path, "/etc")
        await pane.commitRemotePathInput("../tmp")
        XCTAssertEqual(SFTPLocation(url: pane.currentURL)?.path, "/tmp")
        XCTAssertEqual(pane.pathInputText, "alice@example.com:/tmp")

        await pane.commitRemotePathInput("sftp://bob@other.org/data")
        XCTAssertEqual(SFTPLocation(url: pane.currentURL)?.server, SFTPServer(user: "bob", host: "other.org", port: nil))
        XCTAssertEqual(SFTPLocation(url: pane.currentURL)?.path, "/data")
        XCTAssertNil(pane.errorMessage)
    }

    func testCommittingBadRemoteInputKeepsTheFolderAndSaysSo() async {
        let pane = remotePane()
        let before = pane.currentURL
        await pane.commitRemotePathInput("/etc\nrm")
        XCTAssertEqual(pane.currentURL, before)
        XCTAssertNotNil(pane.errorMessage)
    }

    func testRemoteTitleIsFolderThenHostAndLocationTitleStaysNil() {
        let pane = remotePane()
        XCTAssertEqual(pane.remoteTitle, "www — example.com")
        XCTAssertNil(pane.locationTitle)
        XCTAssertEqual(remotePane("/").remoteTitle, "example.com")
        XCTAssertNil(NavigationState(initialURL: homeURL, readDirectory: { _, _ in [] }).remoteTitle)
    }

    func testRemoteTitleWhileConnectingIsTheHostWithAnEllipsis() {
        let pane = remotePane()
        SFTPConnections.shared.states[wwwServer] = .connecting
        defer { SFTPConnections.shared.states[wwwServer] = nil }
        XCTAssertEqual(pane.remoteTitle, "example.com…")
        XCTAssertNil(pane.locationTitle)
    }

    func testTabNameUsesTheRemoteTitleAndThePathTooltipUsesTheServerForm() {
        let tab = WorkspaceTab(initialURL: SFTPLocation(server: wwwServer, path: "/var/www").url)
        XCTAssertEqual(tab.title, "www — example.com")
        XCTAssertTrue(tab.tooltipText.contains("alice@example.com:/var/www"))
    }

    func testRemotePaneSearchesTheCurrentFolderOnly() {
        let pane = remotePane("/var")
        XCTAssertEqual(pane.searchScope, .folder)
        pane.searchScope = .thisMac
        XCTAssertEqual(pane.searchScope, .folder)
        pane.searchScope = .subfolders
        XCTAssertEqual(pane.searchScope, .folder)
        pane.filterText = "log"
        XCTAssertFalse(pane.isSearching)
    }

    func testLeavingTheServerRestoresTheNormalSearchScope() {
        let pane = remotePane("/var")
        pane.navigateTo(homeURL.appendingPathComponent("Documents"))
        XCTAssertFalse(pane.isRemote)
        XCTAssertEqual(pane.searchScope, .standard)
        pane.searchScope = .thisMac
        XCTAssertEqual(pane.searchScope, .thisMac)
    }

    func testLeavingTheServerWithBackRestoresTheScopeAndDropsTheFilter() {
        let pane = NavigationState(initialURL: homeURL, readDirectory: { _, _ in [] })
        pane.navigateTo(SFTPLocation(server: wwwServer, path: "/var").url)
        pane.filterText = "log"
        pane.goBack()
        XCTAssertEqual(pane.searchScope, .standard)
        XCTAssertEqual(pane.filterText, "")
    }

    func testOpeningAServerInADeepSearchPaneHoldsTheScopeAtFolder() {
        let pane = NavigationState(initialURL: homeURL, readDirectory: { _, _ in [] })
        pane.searchScope = .subfolders
        pane.navigateTo(SFTPLocation(server: wwwServer, path: "/var").url)
        XCTAssertEqual(pane.searchScope, .folder)
    }

    func testLocalPaneKeepsAnyScopeItIsGiven() {
        let pane = NavigationState(initialURL: homeURL, readDirectory: { _, _ in [] })
        pane.searchScope = .thisMac
        XCTAssertEqual(pane.searchScope, .thisMac)
    }

    // MARK: Delete Permanently wording (UI-SPEC section 10)

    private func remoteItem(_ name: String, folder: Bool = false, link: Bool = false) -> FileItem {
        FileItem(url: SFTPLocation(server: wwwServer, path: "/var/" + name).url, name: name, isDirectory: folder, isSymlink: link)
    }

    /// `L10n.literal` wraps names in invisible isolation marks, so wording is compared without them.
    private func plain(_ text: String) -> String { text.filter { $0 != "\u{2068}" && $0 != "\u{2069}" } }

    func testDeleteConfirmationForOneFile() {
        let text = RemoteDeleteConfirmation.text(for: [remoteItem("a.txt")])
        XCTAssertEqual(plain(text.title), "Delete “a.txt” permanently?")
        XCTAssertEqual(text.body, "It will be deleted from the server right away. The server has no Trash, so this can’t be undone.")
    }

    func testDeleteConfirmationForOneFolder() {
        let text = RemoteDeleteConfirmation.text(for: [remoteItem("docs", folder: true)])
        XCTAssertEqual(plain(text.title), "Delete “docs” permanently?")
        XCTAssertEqual(text.body, "The folder and everything in it will be deleted from the server right away. The server has no Trash, so this can’t be undone.")
    }

    func testDeleteConfirmationForSeveralItems() {
        let text = RemoteDeleteConfirmation.text(for: [remoteItem("a"), remoteItem("b", folder: true), remoteItem("c")])
        XCTAssertEqual(text.title, "Delete 3 items permanently?")
        XCTAssertEqual(text.body, "They will be deleted from the server right away. The server has no Trash, so this can’t be undone.")
    }

    #endif
}
