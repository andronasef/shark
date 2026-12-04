#if Sparkle
import AppKit
import XCTest
@testable import Shark

/// Paste between this Mac and a throwaway local sshd. Skipped where `/usr/sbin/sshd` is missing.
@MainActor
final class SFTPTransferTests: XCTestCase {
    private var fixture: ThrowawaySSHD!
    private var scratch: URL!

    override func setUp() async throws {
        fixture = try ThrowawaySSHD.start()
        await SFTPService.shared.setExtraOptions(fixture.clientOptions)
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("sk-xfer-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        FileClipboardService.shared.clear()
        if let scratch { try? FileManager.default.removeItem(at: scratch) }
        if let fixture {
            await SFTPService.shared.disconnect(fixture.server)
            await SFTPService.shared.setExtraOptions([])
            await SFTPService.shared.removeControlDirectory()
            fixture.stop()
        }
        fixture = nil
    }

    private func location(_ path: String) -> SFTPLocation { SFTPLocation(server: fixture.server, path: path) }

    /// A folder on the server (made through the file system, since the server serves the same paths).
    private func serverFolder(_ name: String) throws -> URL {
        let dir = fixture.root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testPasteUploadsIntoRemotePane() async throws {
        let bytes = Data((0..<5000).map { UInt8($0 % 251) })
        let local = scratch.appendingPathComponent("up.txt")
        try bytes.write(to: local)
        let dest = try serverFolder("dest")

        FileClipboardService.shared.copy([local])
        let nav = NavigationState(initialURL: location(dest.path).url)
        await nav.reloadCurrentDirectory()
        await nav.paste()

        XCTAssertNil(nav.operationError)
        XCTAssertEqual(try Data(contentsOf: dest.appendingPathComponent("up.txt")), bytes)
        XCTAssertTrue(nav.items.map(\.name).contains("up.txt"))
    }

    /// Server items stay on the app's own clipboard: the system pasteboard never sees an sftp URL (T-23-26).
    func testCopyingServerItemsLeavesThePasteboardWithoutFiles() async throws {
        let dir = try serverFolder("clip")
        try "x".write(to: dir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        let nav = NavigationState(initialURL: location(dir.path).url)
        await nav.reloadCurrentDirectory()
        nav.selectedItemIDs = Set(nav.items.map(\.id))
        nav.copySelected()

        let pasteboard = NSPasteboard.general
        let fileURLs = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        XCTAssertTrue(fileURLs?.isEmpty ?? true)
        XCTAssertEqual(FileClipboardService.shared.getPasteableURLs()?.urls.first?.scheme, "sftp")

        // Copying anything else ends the internal items.
        pasteboard.clearContents()
        pasteboard.setString("other", forType: .string)
        XCTAssertNil(FileClipboardService.shared.getPasteableURLs())
    }
}
#endif
