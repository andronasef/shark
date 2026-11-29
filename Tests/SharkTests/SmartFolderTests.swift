import XCTest
@testable import Shark

@MainActor
final class SmartFolderTests: XCTestCase {
    private func store() -> (SmartFolderStore, UserDefaults, String) {
        let suite = "smart-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return (SmartFolderStore(defaults: defaults), defaults, suite)
    }

    func testSurvivesRelaunchAndRenameRemoveTouchOnlyDefinition() {
        let (store, defaults, _) = store()
        let folder = SmartFolder(name: "Reports", query: "report", scope: .thisMac, rootPath: nil, nameOnly: true)
        store.add(folder)
        XCTAssertEqual(SmartFolderStore(defaults: defaults).items, [folder])
        store.rename(folder.id, to: "  Q1  ")
        XCTAssertEqual(SmartFolderStore(defaults: defaults).items.first?.name, "Q1")
        store.rename(folder.id, to: "   ")
        XCTAssertEqual(store.items.first?.name, "Q1")
        store.remove(folder.id)
        XCTAssertTrue(SmartFolderStore(defaults: defaults).items.isEmpty)
    }

    func testMissingRootIsDetected() {
        XCTAssertTrue(SmartFolder(name: "x", query: "q", scope: .subfolders, rootPath: "/nonexistent-\(UUID().uuidString)", nameOnly: false).rootIsMissing)
        XCTAssertFalse(SmartFolder(name: "x", query: "q", scope: .thisMac, rootPath: nil, nameOnly: false).rootIsMissing)
    }

    func testOnlyDeepSearchesCanBeSaved() {
        let nav = NavigationState(initialURL: URL(fileURLWithPath: "/tmp"), readDirectory: { _, _ in [] })
        XCTAssertFalse(nav.canSaveSmartFolder)
        nav.searchScope = .thisMac
        nav.filterText = "report"
        XCTAssertTrue(nav.canSaveSmartFolder)
    }
}
