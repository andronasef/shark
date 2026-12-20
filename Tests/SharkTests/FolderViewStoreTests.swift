import XCTest
@testable import Shark

/// Every test uses its own temp JSON file and UserDefaults suite, so none touches the user's real store.
@MainActor
final class FolderViewStoreTests: XCTestCase {
    private var dir: URL!
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appending(path: "folder-views-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        suiteName = "folder-views-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        FolderViewStore.shared = nil
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: dir)
    }

    private var file: URL { dir.appending(path: "folder-views.json") }

    private func makeStore(capacity: Int = 1000) -> FolderViewStore {
        FolderViewStore(fileURL: file, defaults: defaults, capacity: capacity)
    }

    private func makePane(_ url: URL, _ store: FolderViewStore?) -> NavigationState {
        NavigationState(initialURL: url, readDirectory: { _, _ in [] }, defaults: defaults, folderViews: store)
    }

    private func folder(_ name: String) throws -> URL {
        let url = dir.appending(path: name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func settings(_ mode: ViewMode = .grid) -> FolderViewSettings {
        FolderViewSettings(viewMode: mode, sortField: .size, sortAscending: false, iconSize: 120, groupField: .kind)
    }

    private func key(_ url: URL) -> String { FolderViewStore.key(for: url)! }

    func testAnUnreadableEntryIsSkippedAndTheRestKept() throws {
        let json = """
        {"/a": {"settings": {"viewMode": "Icons", "sortField": "Size", "sortAscending": false, "iconSize": 90, "groupField": "None"}, "used": 2},
         "/b": {"settings": {"viewMode": "Hologram", "sortField": "Size", "sortAscending": false, "iconSize": 90, "groupField": "None"}, "used": 1}}
        """
        try Data(json.utf8).write(to: file)
        let store = makeStore()
        XCTAssertEqual(store.count, 1)
        XCTAssertNotNil(store.settings(for: "/a"))
    }

    func testAFileThatIsNotAMapIsSetAside() throws {
        try Data("[1, 2".utf8).write(to: file)
        XCTAssertEqual(makeStore().count, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.appendingPathExtension("unreadable").path))
    }

    func testSettingsSurviveNavigatingAwayAndBackAndAReload() throws {
        let a = try folder("A"), b = try folder("B")
        let store = makeStore()
        let pane = makePane(a, store)
        pane.viewMode = .grid
        pane.setSort(field: .size, ascending: false)
        pane.groupField = .kind

        pane.navigateTo(b)
        let defaultSettings = FolderViewSettings(viewMode: .details, sortField: .name, sortAscending: true, iconSize: 80, groupField: .none)
        XCTAssertEqual(pane.viewSettings, defaultSettings)
        pane.goBack()
        XCTAssertEqual(pane.viewSettings.viewMode, .grid)
        XCTAssertEqual(pane.sortField, .size)
        XCTAssertFalse(pane.sortAscending)
        XCTAssertEqual(pane.groupField, .kind)

        store.saveNow()
        let reloaded = makeStore()
        XCTAssertEqual(reloaded.settings(for: key(a)), pane.viewSettings)
        XCTAssertNil(reloaded.settings(for: key(b)), "visiting a folder writes nothing")
    }

    func testNewPaneOnAKnownFolderOpensWithItsSettings() throws {
        let a = try folder("A")
        let store = makeStore()
        store.set(settings(), for: key(a))
        XCTAssertEqual(makePane(a, store).viewSettings, settings())
    }

    func testVirtualLocationsAreNotSaved() throws {
        let a = try folder("A")
        let store = makeStore()
        let pane = makePane(a, store)
        pane.showRecents()
        pane.sortField = .size
        XCTAssertEqual(store.count, 0)
        pane.endSearch()
        pane.filterText = "x"
        pane.sortAscending = false
        XCTAssertEqual(store.count, 0)
        pane.filterText = ""
        pane.searchScope = .folder
        pane.filterText = "x"
        pane.iconSize = 100
        XCTAssertEqual(store.count, 1, "a folder filter is still the folder")
    }

    func testWithoutRememberingWritesNothing() throws {
        let store = makeStore()
        let pane = makePane(try folder("A"), store)
        pane.withoutRemembering { pane.viewMode = .gallery }
        XCTAssertEqual(pane.viewMode, .gallery)
        XCTAssertEqual(store.count, 0)
    }

    func testLeastRecentlyUsedEntryIsDropped() {
        let store = makeStore(capacity: 3)
        for name in ["k1", "k2", "k3"] { store.set(settings(), for: name) }
        _ = store.settings(for: "k1")
        store.set(settings(), for: "k4")
        XCTAssertNotNil(store.settings(for: "k1"))
        XCTAssertNil(store.settings(for: "k2"))
        XCTAssertNotNil(store.settings(for: "k3"))
        XCTAssertNotNil(store.settings(for: "k4"))
    }

    func testMoveCarriesSubfoldersButNotSiblingsWithTheSamePrefix() throws {
        let store = makeStore()
        let x = try folder("x")
        let a = x.appending(path: "a"), b = x.appending(path: "b")
        store.set(settings(.grid), for: key(a))
        store.set(settings(.gallery), for: key(a.appending(path: "sub")))
        store.set(settings(.compact), for: key(x.appending(path: "ab")))
        store.set(settings(.details), for: key(b))
        store.move(from: a, to: b)
        XCTAssertNil(store.settings(for: key(a)))
        XCTAssertEqual(store.settings(for: key(b))?.viewMode, .grid, "the moved entry replaces the one at the target")
        XCTAssertEqual(store.settings(for: key(b.appending(path: "sub")))?.viewMode, .gallery)
        XCTAssertEqual(store.settings(for: key(x.appending(path: "ab")))?.viewMode, .compact)
    }

    func testUseAsDefaultsFeedsGlobalDefault() {
        let store = makeStore()
        let custom = FolderViewSettings(viewMode: .gallery, sortField: .dateModified, sortAscending: false, iconSize: 128, groupField: .kind)
        store.useAsDefaults(custom)
        XCTAssertEqual(store.globalDefault, custom)
        XCTAssertEqual(defaults.string(forKey: "defaultViewMode"), DefaultViewModeSetting.gallery.rawValue)
        defaults.set(500.0, forKey: "defaultIconSize")
        XCTAssertEqual(store.globalDefault.iconSize, 192)
    }

    func testApplyToAllClearsTheStoreAndOpenPanes() throws {
        let a = try folder("A")
        let store = makeStore()
        let pane = makePane(a, store)
        pane.viewMode = .gallery
        pane.sortField = .size
        XCTAssertEqual(store.count, 1)
        store.resetAll()
        XCTAssertEqual(store.count, 0)
        XCTAssertEqual(makeStore().count, 0)
        XCTAssertEqual(pane.viewSettings, store.globalDefault)
    }

    func testRenameUndoAndRedoMoveTheEntry() async throws {
        let a = try folder("A")
        let b = dir.appending(path: "B")
        let store = makeStore()
        FolderViewStore.shared = store
        store.set(settings(), for: key(a))
        try FileManager.default.moveItem(at: a, to: b)
        let undo = FileUndoService()
        undo.record(.rename(original: a, current: b))
        XCTAssertNil(store.settings(for: key(a)))
        XCTAssertEqual(store.settings(for: key(b)), settings())
        try await undo.undo()
        XCTAssertEqual(store.settings(for: key(a)), settings())
        XCTAssertNil(store.settings(for: key(b)))
        try await undo.redo()
        XCTAssertEqual(store.settings(for: key(b)), settings())
    }

    func testCorruptFileStartsEmpty() throws {
        try Data("not json".utf8).write(to: file)
        XCTAssertEqual(makeStore().count, 0)
    }

    func testKeyIgnoresNonFolderURLs() {
        XCTAssertEqual(FolderViewStore.key(for: URL(fileURLWithPath: "/tmp/x/../y")), URL(fileURLWithPath: "/tmp/y").standardizedFileURL.path)
        XCTAssertNil(FolderViewStore.key(for: URL(string: "https://example.com/a")!))
    }

    #if Sparkle
    func testServerKeyAndFileNeverContainAPassword() throws {
        let store = makeStore()
        let url = URL(string: "sftp://bob:secret@example.com:22/srv/www/")!
        XCTAssertEqual(FolderViewStore.key(for: url), "sftp://bob@example.com:/srv/www")
        XCTAssertEqual(FolderViewStore.key(for: URL(string: "sftp://bob@example.com:2222/srv")!), "sftp://bob@example.com:2222:/srv")
        XCTAssertNil(FolderViewStore.key(for: URL(string: "sftp://bob@example.com")!), "an unresolved home has no key")
        store.set(settings(), for: FolderViewStore.key(for: url)!)
        store.saveNow()
        let json = try String(contentsOf: file, encoding: .utf8)
        XCTAssertFalse(json.contains("secret"))
        XCTAssertTrue(json.contains("bob@example.com"))
    }
    #endif
}
