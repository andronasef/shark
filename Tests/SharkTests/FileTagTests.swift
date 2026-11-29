import XCTest
@testable import Shark

final class FileTagTests: XCTestCase {
    private func tempFile() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("a.txt")
        try Data("x".utf8).write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return url
    }

    func testDecodeWithAndWithoutColor() throws {
        let data = try PropertyListSerialization.data(fromPropertyList: ["Red\n6", "Work", "Blue"], format: .binary, options: 0)
        let tags = TagStore.decode(data)
        XCTAssertEqual(tags.map(\.name), ["Red", "Work", "Blue"])
        XCTAssertEqual(tags[0].color, 6)
        XCTAssertEqual(tags[1].color, 0)
        XCTAssertEqual(tags[2].color, 4, "a standard name without an index gets its color from the name")
    }

    func testWriteReadRoundTripAndClear() throws {
        let url = try tempFile()
        try TagStore.write([FileTag(name: "Green", color: 2), FileTag(name: "Taxes", color: 0)], to: url)
        XCTAssertEqual(TagStore.read(url).map(\.name), ["Green", "Taxes"])
        try TagStore.write([], to: url)
        XCTAssertTrue(TagStore.read(url).isEmpty)
    }

    func testToggleAddsThenRemovesAndReportsPrevious() throws {
        let a = try tempFile(), b = try tempFile()
        let red = FileTag.standard.first { $0.name == "Red" }!
        try TagStore.write([red], to: a)
        let first = try TagStore.toggle(red, on: [a, b])
        XCTAssertEqual(TagStore.read(b).map(\.name), ["Red"], "not every item had it, so it is added")
        XCTAssertEqual(first.first { $0.url == b }?.previous, [])
        _ = try TagStore.toggle(red, on: [a, b])
        XCTAssertTrue(TagStore.read(a).isEmpty && TagStore.read(b).isEmpty, "every item had it, so it is removed")
    }

    func testSetReplaces() throws {
        let url = try tempFile()
        try TagStore.write([FileTag(name: "Old", color: 0)], to: url)
        _ = try TagStore.set(names: ["Blue", "New"], on: [url])
        XCTAssertEqual(TagStore.read(url).map(\.name), ["Blue", "New"])
    }

    func testTagNamesMatchWithoutRegardToCase() throws {
        let url = try tempFile()
        try TagStore.write([FileTag(name: "Red", color: 6)], to: url)
        try TagStore.toggle(FileTag(name: "red", color: 0), on: [url])
        XCTAssertTrue(TagStore.read(url).isEmpty, "red is Red, so toggling removes it")
        _ = try TagStore.set(names: ["green", "Taxes"], on: [url])
        XCTAssertEqual(TagStore.read(url), [FileTag(name: "Green", color: 2), FileTag(name: "Taxes", color: 0)])
    }

    func testFailedWriteReportsWhatWasAlreadyChanged() throws {
        let good = try tempFile()
        let missing = good.deletingLastPathComponent().appendingPathComponent("gone-\(UUID().uuidString)")
        do {
            _ = try TagStore.toggle(FileTag.standard[0], on: [good, missing])
            XCTFail("the missing file cannot be tagged")
        } catch let partial as PartialTagWrite {
            XCTAssertEqual(partial.changed.map(\.url), [good])
            XCTAssertEqual(TagStore.read(good).map(\.name), ["Red"], "the first item stays retagged")
        }
    }

    func testSortKey() {
        let item = FileItem(url: URL(fileURLWithPath: "/x"), name: "x", isDirectory: false, tags: [FileTag(name: "A", color: 0), FileTag(name: "B", color: 0)])
        XCTAssertEqual(item.tagsSortKey, "A,B")
    }

    @MainActor func testUndoRestoresTags() async throws {
        let url = try tempFile()
        let red = FileTag.standard.first { $0.name == "Red" }!
        try TagStore.write([red], to: url)
        let undo = FileUndoService()
        undo.record(.retag(changes: [(url: url, before: [], after: [red])]))
        try await undo.undo()
        XCTAssertTrue(TagStore.read(url).isEmpty)
        try await undo.redo()
        XCTAssertEqual(TagStore.read(url).map(\.name), ["Red"])
    }
}
