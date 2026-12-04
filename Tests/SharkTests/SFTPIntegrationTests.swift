#if Sparkle
import XCTest
@testable import Shark

/// End to end against a throwaway local sshd. Skipped where `/usr/sbin/sshd` is missing.
@MainActor
final class SFTPIntegrationTests: XCTestCase {
    private var fixture: ThrowawaySSHD!

    override func setUp() async throws {
        fixture = try ThrowawaySSHD.start()
        await SFTPService.shared.setExtraOptions(fixture.clientOptions)
    }

    override func tearDown() async throws {
        if let fixture {
            await SFTPService.shared.disconnect(fixture.server)
            await SFTPService.shared.setExtraOptions([])
            await SFTPService.shared.removeControlDirectory()
            fixture.stop()
        }
        fixture = nil
    }

    private func location(_ path: String) -> SFTPLocation {
        SFTPLocation(server: fixture.server, path: path)
    }

    func testPaneListsRemoteFolder() async throws {
        let fm = FileManager.default
        let dir = fixture.root.appendingPathComponent("list")
        try fm.createDirectory(at: dir.appendingPathComponent("b folder"), withIntermediateDirectories: true)
        try "a".write(to: dir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        try "u".write(to: dir.appendingPathComponent("ünï.txt"), atomically: true, encoding: .utf8)

        let nav = NavigationState(initialURL: location(dir.path).url)
        await nav.reloadCurrentDirectory()
        XCTAssertNil(nav.errorMessage)
        XCTAssertEqual(Set(nav.items.map(\.name)), ["a.txt", "b folder", "ünï.txt"])
        XCTAssertEqual(nav.items.count, 3)
        XCTAssertTrue(try XCTUnwrap(nav.items.first { $0.name == "b folder" }).isDirectory)

        // Every reload reads the server again.
        try "c".write(to: dir.appendingPathComponent("c.txt"), atomically: true, encoding: .utf8)
        await nav.reloadCurrentDirectory()
        XCTAssertTrue(nav.items.map(\.name).contains("c.txt"))
    }
}
#endif
