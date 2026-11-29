import XCTest
@testable import Shark

final class LinkTests: XCTestCase {
    func testAliasAndSymlinkAreRealAndNamedSafely() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("link-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("note.txt")
        try "hi".write(to: file, atomically: true, encoding: .utf8)

        let ops = FileOperationsService.shared
        let alias = try await ops.makeLinks(items: [file], symbolic: false)[0]
        XCTAssertEqual(alias.lastPathComponent, "note alias.txt")
        XCTAssertEqual(try URL(resolvingAliasFileAt: alias).standardizedFileURL.path, file.resolvingSymlinksInPath().path)

        let link = try await ops.makeLinks(items: [file], symbolic: true)[0]
        XCTAssertEqual(link.lastPathComponent, "note alias 2.txt")
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: link.path), file.path)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "hi")
    }
}
