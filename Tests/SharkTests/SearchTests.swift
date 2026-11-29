import XCTest
@testable import Shark

final class SearchTests: XCTestCase {
    private func makeTree() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("search-\(UUID().uuidString)")
        let sub = root.appendingPathComponent("a/b")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        for path in ["report.txt", "a/Report final.pdf", "a/b/notes.md", "a/b/deep-report.doc"] {
            FileManager.default.createFile(atPath: root.appendingPathComponent(path).path, contents: Data())
        }
        return root
    }

    func testWalkFindsNestedNamesAndReportsProgress() async throws {
        let root = try makeTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let found = LockedBox<[String]>([])
        let visited = LockedBox(0)
        await FolderWalk.run(root: root, text: "report", showHidden: false,
                             onMatches: { urls in found.update { $0 += urls.map(\.lastPathComponent) } },
                             onProgress: { n in visited.update { $0 = n } })
        XCTAssertEqual(Set(found.value), ["report.txt", "Report final.pdf", "deep-report.doc"])
        XCTAssertGreaterThanOrEqual(visited.value, 6)
    }

    func testWalkUsesAcceptClosureInsteadOfName() async throws {
        let root = try makeTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let found = LockedBox<[String]>([])
        await FolderWalk.run(root: root, text: "", showHidden: false, accept: { $0.pathExtension == "md" },
                             onMatches: { urls in found.update { $0 += urls.map(\.lastPathComponent) } }, onProgress: { _ in })
        XCTAssertEqual(found.value, ["notes.md"])
    }

    @MainActor
    func testRecentsIsASearchResultViewUntilEnded() {
        let nav = NavigationState(initialURL: URL(fileURLWithPath: "/tmp"), readDirectory: { _, _ in [] })
        nav.showRecents()
        XCTAssertTrue(nav.showsRecents)
        XCTAssertTrue(nav.isShowingSearchResults)
        nav.endSearch()
        XCTAssertFalse(nav.showsRecents)
        XCTAssertFalse(nav.isShowingSearchResults)
    }

    @MainActor
    func testVirtualPlacesNameTheTabAndPathBarInsteadOfThePreviousFolder() {
        let tab = WorkspaceTab(initialURL: URL(fileURLWithPath: "/tmp"))
        let nav = tab.primaryPane
        XCTAssertNil(nav.locationTitle)
        XCTAssertEqual(tab.title, "tmp")
        nav.showRecents()
        XCTAssertEqual(nav.locationTitle, "Recents")
        XCTAssertEqual(tab.title, "Recents")
        XCTAssertEqual(tab.tooltipText, "Recents")
        nav.showTag(FileTag.standard[0])
        XCTAssertEqual(nav.locationTitle, FileTag.standard[0].displayName)
        XCTAssertEqual(tab.title, FileTag.standard[0].displayName)
        nav.endSearch()
        XCTAssertNil(nav.locationTitle)
        XCTAssertEqual(tab.title, "tmp")
    }

    @MainActor
    func testBackLeavesATagViewWithNoHistoryAndForwardEndsSearch() {
        let nav = NavigationState(initialURL: URL(fileURLWithPath: "/tmp"), readDirectory: { _, _ in [] })
        XCTAssertFalse(nav.canGoBack)
        nav.showRecents()
        XCTAssertTrue(nav.canGoBack)
        nav.goBack()
        XCTAssertFalse(nav.showsRecents)
        nav.navigateTo(URL(fileURLWithPath: "/usr"))
        nav.goBack()
        nav.showRecents()
        nav.goForward()
        XCTAssertFalse(nav.isShowingSearchResults)
        XCTAssertEqual(nav.currentURL.path, "/usr")
    }

    @MainActor
    func testChosenSortSurvivesInsideASearchAndResetsForTheNextOne() {
        let nav = NavigationState(initialURL: URL(fileURLWithPath: "/tmp"), readDirectory: { _, _ in [] })
        nav.showRecents()
        XCTAssertTrue(nav.bestMatchOrder)
        nav.sortField = .size
        XCTAssertFalse(nav.bestMatchOrder)
        nav.showTag(FileTag.standard[0])
        XCTAssertFalse(nav.bestMatchOrder)
        nav.endSearch()
        nav.showRecents()
        XCTAssertTrue(nav.bestMatchOrder)
    }

    @MainActor
    func testOpeningRecentsOrATagDeselectsTheSmartFolder() {
        let nav = NavigationState(initialURL: URL(fileURLWithPath: "/tmp"), readDirectory: { _, _ in [] })
        nav.activeSmartFolderID = UUID()
        nav.showRecents()
        XCTAssertNil(nav.activeSmartFolderID)
        nav.activeSmartFolderID = UUID()
        nav.showTag(FileTag.standard[0])
        XCTAssertNil(nav.activeSmartFolderID)
    }

    @MainActor
    func testToolbarSearchDefaultsToSubfoldersAndResetsThere() {
        let nav = NavigationState(initialURL: URL(fileURLWithPath: "/tmp"), readDirectory: { _, _ in [] })
        XCTAssertEqual(nav.searchScope, .subfolders)
        XCTAssertFalse(nav.isShowingSearchResults, "An empty search shows the folder itself")
        nav.searchScope = .thisMac
        nav.filterText = "x"
        nav.endSearch()
        XCTAssertEqual(nav.searchScope, .subfolders)
        XCTAssertEqual(nav.filterText, "")
    }

    @MainActor
    func testTypingNarrowsARecentsListByName() {
        let nav = NavigationState(initialURL: URL(fileURLWithPath: "/tmp"), readDirectory: { _, _ in [] })
        nav.showRecents()
        nav.searchResults = ["report.txt", "photo.png"].map { FileItem(url: URL(fileURLWithPath: "/tmp/\($0)"), name: $0, isDirectory: false) }
        nav.items = []
        XCTAssertEqual(nav.filteredAndSortedItems.count, 2)
        nav.filterText = "rep"
        XCTAssertEqual(nav.filteredAndSortedItems.map(\.name), ["report.txt"])
        XCTAssertTrue(nav.showsRecents)
    }

    func testCancelledWalkStopsEarly() async throws {
        let root = try makeTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let task = Task { await FolderWalk.run(root: root, text: "x", showHidden: false, onMatches: { _ in }, onProgress: { _ in }) }
        task.cancel()
        await task.value
    }

    func testWorkingFolderScanSkipsJunkAndSortsByAccessDate() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("scan-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = FileManager.default
        for dir in ["node_modules", "Thing.app/Contents"] { try fm.createDirectory(at: root.appendingPathComponent(dir), withIntermediateDirectories: true) }
        func make(_ path: String, daysAgo: Double) {
            let url = root.appendingPathComponent(path)
            fm.createFile(atPath: url.path, contents: Data())
            let atime = timeval(tv_sec: Int(Date().timeIntervalSince1970 - daysAgo * 86_400), tv_usec: 0)
            var times = [atime, atime]
            utimes(url.path, &times)
        }
        make("older.txt", daysAgo: 2)
        make("newer.txt", daysAgo: 1)
        make("ancient.txt", daysAgo: 90)
        make(".hidden.txt", daysAgo: 0)
        make("node_modules/dep.txt", daysAgo: 0)
        make("Thing.app/Contents/inner.txt", daysAgo: 0)
        let since = Date().addingTimeInterval(-30 * 86_400)
        let found = WorkingFolderScan.scan(roots: [root]) { _, values in
            values.isDirectory != true && (values.contentAccessDate ?? .distantPast) >= since
        }
        XCTAssertEqual(found.map(\.lastPathComponent), ["newer.txt", "older.txt"])
    }

    func testNameOnlyPredicateSkipsContents() {
        XCTAssertFalse(SearchPredicates.spotlight(for: "x", nameOnly: true).predicateFormat.contains("kMDItemTextContent"))
        XCTAssertTrue(SearchPredicates.spotlight(for: "x", nameOnly: false).predicateFormat.contains("kMDItemTextContent"))
    }

    @MainActor
    func testEndSearchRestoresFolderAndPasteIsRefused() {
        let nav = NavigationState(initialURL: URL(fileURLWithPath: "/tmp"), readDirectory: { _, _ in [] })
        nav.searchScope = .thisMac
        nav.filterText = "report"
        XCTAssertTrue(nav.isShowingSearchResults)
        nav.requestedNewItemType = .folder
        XCTAssertNil(nav.requestedNewItemType)
        XCTAssertNotNil(nav.operationError)
        nav.goBack()
        XCTAssertFalse(nav.isShowingSearchResults)
        XCTAssertEqual(nav.filterText, "")
        XCTAssertEqual(nav.currentURL.path, "/private/tmp".replacingOccurrences(of: "/private", with: ""))
    }
}

private final class LockedBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: T
    init(_ value: T) { stored = value }
    var value: T { lock.lock(); defer { lock.unlock() }; return stored }
    func update(_ change: (inout T) -> Void) { lock.lock(); change(&stored); lock.unlock() }
}
