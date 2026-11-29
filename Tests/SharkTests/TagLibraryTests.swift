import XCTest
@testable import Shark

@MainActor
final class TagLibraryTests: XCTestCase {
    private func library() -> (TagLibrary, UserDefaults) {
        let suite = "tags-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return (TagLibrary(defaults: defaults), defaults)
    }

    func testStartsWithFinderColorsAndPersistsEdits() {
        let (library, defaults) = library()
        XCTAssertEqual(library.tags, FileTag.standard)

        XCTAssertTrue(library.add(FileTag(name: "Work", color: 4)))
        XCTAssertFalse(library.add(FileTag(name: "work")), "names match without case, like Finder")
        library.replace("Red", with: FileTag(name: "Urgent", color: 6))
        library.replace("Gray", with: nil)

        let reloaded = TagLibrary(defaults: defaults).tags
        XCTAssertEqual(reloaded.first, FileTag(name: "Urgent", color: 6))
        XCTAssertFalse(reloaded.contains { $0.name == "Gray" })
        XCTAssertEqual(reloaded.last, FileTag(name: "Work", color: 4))
    }

    func testLearnsOnlyUnknownTagsFromFiles() {
        let (library, _) = library()
        library.learn([FileTag(name: "red", color: 6), FileTag(name: "Invoices", color: 2), FileTag(name: "Invoices", color: 2)])
        XCTAssertEqual(library.tags.count, FileTag.standard.count + 1)
        XCTAssertEqual(library.tags.last, FileTag(name: "Invoices", color: 2))
    }

    func testRenameRewritesTheTagOnFilesAndKeepsTheOthers() async throws {
        let (library, _) = library()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("a.txt")
        try Data().write(to: file)
        try TagStore.write([FileTag(name: "Red", color: 6), FileTag(name: "Work", color: 4)], to: file)

        await TagActions.apply(FileTag(name: "Urgent", color: 7), replacing: "Red", on: [file], library: library)
        XCTAssertEqual(TagStore.read(file), [FileTag(name: "Urgent", color: 7), FileTag(name: "Work", color: 4)])
        XCTAssertEqual(library.tags.first, FileTag(name: "Urgent", color: 7))

        await TagActions.apply(nil, replacing: "Work", on: [file], library: library)
        XCTAssertEqual(TagStore.read(file), [FileTag(name: "Urgent", color: 7)])
    }
}

@MainActor
final class TagCustomColorTests: XCTestCase {
    func testCustomColorFollowsRenameAndDropsOnDelete() {
        let defaults = UserDefaults(suiteName: "TagCustomColorTests")!
        defaults.removePersistentDomain(forName: "TagCustomColorTests")
        let library = TagLibrary(defaults: defaults)
        library.setCustomColor(.systemPink, for: "Red")
        XCTAssertNotNil(library.customColor(for: "red"))
        XCTAssertNotNil(TagLibrary(defaults: defaults).customColor(for: "Red"), "saved across launches")
        library.replace("Red", with: FileTag(name: "Hot", color: 6))
        XCTAssertNil(library.customColor(for: "Red"))
        XCTAssertNotNil(library.customColor(for: "Hot"))
        library.replace("Hot", with: nil)
        XCTAssertNil(library.customColor(for: "Hot"))
    }
}
