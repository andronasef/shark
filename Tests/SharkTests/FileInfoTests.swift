import XCTest
@testable import Shark

final class FileInfoTests: XCTestCase {
    private func makeFile() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("info-\(UUID().uuidString).txt")
        try "x".write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func testCommentRoundTripAndClear() throws {
        let url = try makeFile()
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertNil(FileInfoService.comment(of: url))
        try FileInfoService.setComment("héllo", on: url)
        XCTAssertEqual(FileInfoService.comment(of: url), "héllo")
        try FileInfoService.setComment("", on: url)
        XCTAssertNil(FileInfoService.comment(of: url))
        XCTAssertNoThrow(try FileInfoService.setComment("", on: url))
    }

    func testLockedToggles() throws {
        let url = try makeFile()
        defer { try? FileInfoService.setLocked(false, on: url); try? FileManager.default.removeItem(at: url) }
        XCTAssertFalse(FileInfoService.isLocked(url))
        try FileInfoService.setLocked(true, on: url)
        XCTAssertTrue(FileInfoService.isLocked(url))
        try FileInfoService.setLocked(false, on: url)
        XCTAssertFalse(FileInfoService.isLocked(url))
    }

    func testKindSummaryCountsMostCommonFirst() {
        func item(_ name: String, _ kind: String) -> FileItem {
            FileItem(url: URL(fileURLWithPath: "/\(name)"), name: name, isDirectory: false, kindDescription: kind)
        }
        let summary = FileInfoService.kindSummary([item("a", "PDF"), item("b", "Text"), item("c", "Text")])
        XCTAssertEqual(summary, "2 Text, 1 PDF")
    }

    @MainActor
    func testFoldersAndPackagesGetNoOpenWithOrChangeAll() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("info-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try makeFile()
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(FileInfoService.apps(toOpen: [folder]).apps.isEmpty)
        XCTAssertTrue(FileInfoService.apps(toOpen: [file, folder]).apps.isEmpty)
    }

    @MainActor
    func testDefaultAppComesFirstWhenThereIsOne() throws {
        let file = try makeFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let info = FileInfoService.apps(toOpen: [file])
        if let defaultApp = info.defaultApp { XCTAssertEqual(info.apps.first, defaultApp) }
        XCTAssertFalse(info.apps.isEmpty)
    }

    @MainActor
    func testTextFilesShareAnOpenWithApp() throws {
        let a = try makeFile(), b = try makeFile()
        defer { try? FileManager.default.removeItem(at: a); try? FileManager.default.removeItem(at: b) }
        XCTAssertFalse(FileInfoService.apps(toOpen: [a, b]).apps.isEmpty)
    }
}
