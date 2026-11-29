import XCTest
@testable import Shark

@MainActor
final class SystemFileActionsTests: XCTestCase {
    private func file(_ name: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("print-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent(name)
        FileManager.default.createFile(atPath: url.path, contents: Data("x".utf8))
        return url
    }

    func testPrintableKinds() throws {
        XCTAssertNotNil(SystemFileActions.printable(try file("b.pdf")))
        XCTAssertNotNil(SystemFileActions.printable(try file("b.txt")))
        XCTAssertNil(SystemFileActions.printable(try file("b.zip")))
    }

    func testCanPrintNeedsEveryFilePrintable() throws {
        let pdf = try file("b.pdf"), txt = try file("c.txt"), zip = try file("d.zip")
        XCTAssertFalse(SystemFileActions.canPrint([]))
        XCTAssertTrue(SystemFileActions.canPrint([pdf, txt]))
        XCTAssertFalse(SystemFileActions.canPrint([pdf, zip]))
    }
}
