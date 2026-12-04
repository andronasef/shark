#if Sparkle
import AppKit
import XCTest
@testable import Shark

/// Whether the server's copy moved on: minute resolution and size, nothing else.
final class EditConflictTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_700_000_040) // a whole minute

    func testSameMinuteAndSizeIsNoConflict() {
        let recorded = EditBaseline(modified: base.addingTimeInterval(5), size: 10)
        let current = EditBaseline(modified: base.addingTimeInterval(55), size: 10)
        XCTAssertFalse(EditConflict.isConflict(recorded: recorded, current: current))
    }

    func testNextMinuteIsAConflict() {
        let recorded = EditBaseline(modified: base.addingTimeInterval(55), size: 10)
        let current = EditBaseline(modified: base.addingTimeInterval(61), size: 10)
        XCTAssertTrue(EditConflict.isConflict(recorded: recorded, current: current))
    }

    func testDifferentSizeIsAConflict() {
        let recorded = EditBaseline(modified: base, size: 10)
        XCTAssertTrue(EditConflict.isConflict(recorded: recorded, current: EditBaseline(modified: base, size: 11)))
    }

    func testMissingFileIsAConflict() {
        XCTAssertTrue(EditConflict.isConflict(recorded: EditBaseline(modified: base, size: 10), current: nil))
    }
}

/// Opening a file on a throwaway local sshd, saving it, and what the server then has.
@MainActor
final class RemoteEditTests: XCTestCase {
    private var fixture: ThrowawaySSHD!

    override func setUp() async throws {
        fixture = try ThrowawaySSHD.start()
        await SFTPService.shared.setExtraOptions(fixture.clientOptions)
    }

    override func tearDown() async throws {
        RemoteEditCache.shared.clear()
        for row in SFTPTransfers.shared.operations { row.dismiss() }
        if let fixture {
            await SFTPService.shared.disconnect(fixture.server)
            await SFTPService.shared.setExtraOptions([])
            await SFTPService.shared.removeControlDirectory()
            fixture.stop()
        }
        fixture = nil
    }

    /// A file on the server (made through the file system, since the server serves the same paths).
    private func serverFile(_ name: String, _ text: String) throws -> (url: URL, location: SFTPLocation) {
        let dir = fixture.root.appendingPathComponent("e")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return (url, SFTPLocation(server: fixture.server, path: url.path))
    }

    private func waitUntil(_ seconds: Double = 5, _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    /// Opens `location` and returns the local copy it handed to the launch closure.
    private func open(_ location: SFTPLocation) async throws -> URL {
        var opened: URL?
        try await RemoteEditCache.shared.open(location) { opened = $0 }
        return try XCTUnwrap(opened)
    }

    func testSaveUploads() async throws {
        let (server, location) = try serverFile("note.txt", "old bytes\n")
        let opening = L10n.format("Opening “%@”", L10n.literal("note.txt"))
        var sawOpeningRow = false
        var local: URL?
        try await RemoteEditCache.shared.open(location) { url in
            sawOpeningRow = SFTPTransfers.shared.operations.contains { $0.control.title == opening }
            local = url
        }
        let copy = try XCTUnwrap(local)

        XCTAssertTrue(sawOpeningRow)
        XCTAssertEqual(try Data(contentsOf: copy), Data("old bytes\n".utf8))
        let mode = try FileManager.default.attributesOfItem(atPath: copy.deletingLastPathComponent().path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o700)

        // The fetch wrote the copy, and writing it is not a save.
        try await Task.sleep(for: .milliseconds(1500))
        XCTAssertNil(SFTPTransfers.shared.notice)
        XCTAssertEqual(try String(contentsOf: server, encoding: .utf8), "old bytes\n")

        try Data("new bytes, a little longer\n".utf8).write(to: copy)
        let uploaded = await waitUntil { (try? String(contentsOf: server, encoding: .utf8)) == "new bytes, a little longer\n" }
        XCTAssertTrue(uploaded)
        let notice = await waitUntil { SFTPTransfers.shared.notice != nil }
        XCTAssertTrue(notice)
        XCTAssertEqual(SFTPTransfers.shared.notice, L10n.format("Uploaded “%@”", L10n.literal("note.txt")))
    }

    func testOpeningAgainFetchesTheServersCurrentBytes() async throws {
        let (server, location) = try serverFile("again.txt", "one\n")
        let first = try await open(location)
        XCTAssertEqual(try String(contentsOf: first, encoding: .utf8), "one\n")

        try Data("two, changed elsewhere\n".utf8).write(to: server)
        let second = try await open(location)
        XCTAssertEqual(try String(contentsOf: second, encoding: .utf8), "two, changed elsewhere\n")
    }
}
#endif
