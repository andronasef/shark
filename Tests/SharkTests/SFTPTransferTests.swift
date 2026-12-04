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
        for row in SFTPTransfers.shared.operations { row.dismiss() }
        if let scratch { try? FileManager.default.removeItem(at: scratch) }
        if let fixture {
            await SFTPService.shared.disconnect(fixture.server)
            await SFTPService.shared.setExtraOptions([])
            await SFTPService.shared.setBandwidthLimit(nil)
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

    // MARK: Directions

    func testDownloadsAFileAndAFolderKeepingModifiedTime() async throws {
        let fm = FileManager.default
        let source = try serverFolder("down")
        let bytes = Data((0..<3000).map { UInt8($0 % 199) })
        let file = source.appendingPathComponent("a.txt")
        try bytes.write(to: file)
        let stamp = Date(timeIntervalSince1970: 1_600_000_000)
        try fm.setAttributes([.modificationDate: stamp], ofItemAtPath: file.path)
        let folder = source.appendingPathComponent("dir")
        try fm.createDirectory(at: folder.appendingPathComponent("inner"), withIntermediateDirectories: true)
        try Data("nested".utf8).write(to: folder.appendingPathComponent("inner/n.txt"))

        let into = scratch.appendingPathComponent("into")
        try fm.createDirectory(at: into, withIntermediateDirectories: true)
        FileClipboardService.shared.copy([location(file.path).url, location(folder.path).url])
        let nav = NavigationState(initialURL: into)
        await nav.paste()

        XCTAssertNil(nav.operationError)
        XCTAssertEqual(try Data(contentsOf: into.appendingPathComponent("a.txt")), bytes)
        XCTAssertEqual(try Data(contentsOf: into.appendingPathComponent("dir/inner/n.txt")), Data("nested".utf8))
        let modified = try XCTUnwrap(fm.attributesOfItem(atPath: into.appendingPathComponent("a.txt").path)[.modificationDate] as? Date)
        XCTAssertLessThan(abs(modified.timeIntervalSince(stamp)), 1)
        XCTAssertTrue(fm.fileExists(atPath: file.path), "a copy leaves the server file")
    }

    func testCutRemoteToLocalRemovesTheServerSource() async throws {
        let fm = FileManager.default
        let source = try serverFolder("cut-down")
        let file = source.appendingPathComponent("gone.txt")
        try Data("x".utf8).write(to: file)
        let into = scratch.appendingPathComponent("into")
        try fm.createDirectory(at: into, withIntermediateDirectories: true)

        FileClipboardService.shared.cut([location(file.path).url])
        await NavigationState(initialURL: into).paste()

        XCTAssertTrue(fm.fileExists(atPath: into.appendingPathComponent("gone.txt").path))
        XCTAssertFalse(fm.fileExists(atPath: file.path))
    }

    func testCutLocalToRemoteSendsTheMacSourceToTheTrash() async throws {
        let fm = FileManager.default
        let name = "sk-cut-\(UUID().uuidString.prefix(8)).txt"
        let local = scratch.appendingPathComponent(name)
        try Data("up".utf8).write(to: local)
        let dest = try serverFolder("cut-up")
        defer {
            if let trash = fm.urls(for: .trashDirectory, in: .userDomainMask).first {
                try? fm.removeItem(at: trash.appendingPathComponent(name))
            }
        }

        FileClipboardService.shared.cut([local])
        let nav = NavigationState(initialURL: location(dest.path).url)
        await nav.paste()

        XCTAssertNil(nav.operationError)
        XCTAssertEqual(try Data(contentsOf: dest.appendingPathComponent(name)), Data("up".utf8))
        XCTAssertFalse(fm.fileExists(atPath: local.path))
    }

    func testCutWithinOneServerRenamesInPlace() async throws {
        let fm = FileManager.default
        let from = try serverFolder("mv-a")
        let to = try serverFolder("mv-b")
        let file = from.appendingPathComponent("f.txt")
        try Data("same".utf8).write(to: file)
        let inode = try XCTUnwrap(fm.attributesOfItem(atPath: file.path)[.systemFileNumber] as? Int)

        FileClipboardService.shared.cut([location(file.path).url])
        await NavigationState(initialURL: location(to.path).url).paste()

        let moved = to.appendingPathComponent("f.txt")
        XCTAssertFalse(fm.fileExists(atPath: file.path))
        // Same inode: the server renamed the file, nothing was downloaded and uploaded again.
        XCTAssertEqual(try fm.attributesOfItem(atPath: moved.path)[.systemFileNumber] as? Int, inode)
    }

    func testCopyWithinOneServerGoesThroughARelayThatIsRemoved() async throws {
        let fm = FileManager.default
        let from = try serverFolder("cp-a")
        let to = try serverFolder("cp-b")
        let file = from.appendingPathComponent("f.txt")
        try Data("dup".utf8).write(to: file)

        FileClipboardService.shared.copy([location(file.path).url])
        let nav = NavigationState(initialURL: location(to.path).url)
        await nav.paste()

        XCTAssertNil(nav.operationError)
        XCTAssertEqual(try Data(contentsOf: to.appendingPathComponent("f.txt")), Data("dup".utf8))
        XCTAssertTrue(fm.fileExists(atPath: file.path))
        let control = try await SFTPService.shared.controlPath(for: fixture.server)
        let leftovers = try fm.contentsOfDirectory(atPath: (control as NSString).deletingLastPathComponent).filter { $0.hasPrefix("relay-") }
        XCTAssertEqual(leftovers, [])
    }

    // MARK: Cancel and failure

    func testCancellingADownloadLeavesNoPartialFile() async throws {
        let fm = FileManager.default
        let source = try serverFolder("big")
        let file = source.appendingPathComponent("big.bin")
        try Data(count: 20 * 1024 * 1024).write(to: file)
        let into = scratch.appendingPathComponent("into")
        try fm.createDirectory(at: into, withIntermediateDirectories: true)
        // About 5 MB/s, so the 20 MB file takes seconds and the cancel lands mid-transfer.
        await SFTPService.shared.setBandwidthLimit(40_000)

        FileClipboardService.shared.copy([location(file.path).url])
        let nav = NavigationState(initialURL: into)
        let paste = Task { await nav.paste() }
        var row: TransferOperation?
        for _ in 0..<100 where row == nil {
            try await Task.sleep(for: .milliseconds(100))
            row = SFTPTransfers.shared.operations.first { $0.kind == .download && $0.control.snapshot.done > 0 }
        }
        let running = try XCTUnwrap(row, "no progress was reported")
        XCTAssertFalse(running.isPausable)
        running.cancel()
        await paste.value

        XCTAssertEqual(try fm.contentsOfDirectory(atPath: into.path), [])
        XCTAssertNil(nav.operationError)
        XCTAssertFalse(SFTPTransfers.shared.operations.contains { $0.id == running.id })
    }

    func testPermissionDeniedShowsAFailedRowThatRetryCompletes() async throws {
        let fm = FileManager.default
        let dest = try serverFolder("locked")
        let local = scratch.appendingPathComponent("r.txt")
        try Data("retry".utf8).write(to: local)
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dest.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dest.path) }

        FileClipboardService.shared.copy([local])
        let nav = NavigationState(initialURL: location(dest.path).url)
        await nav.paste()

        XCTAssertEqual(nav.operationError, "Paste failed: Permission denied on the server.")
        // Finished rows of earlier runs linger for 1.5 s, so pick the failed one.
        let row = try XCTUnwrap(SFTPTransfers.shared.operations.first { if case .failed = $0.phase { true } else { false } })
        XCTAssertEqual(row.detail, "Permission denied on the server.")
        let retry = try XCTUnwrap(row.retry)

        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dest.path)
        retry()
        for _ in 0..<50 where !fm.fileExists(atPath: dest.appendingPathComponent("r.txt").path) {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(try Data(contentsOf: dest.appendingPathComponent("r.txt")), Data("retry".utf8))
        XCTAssertFalse(SFTPTransfers.shared.operations.contains { $0.id == row.id })
    }
}

/// No server needed.
@MainActor
final class SFTPTransferUnitTests: XCTestCase {
    func testLimiterRunsTwoPerServerAndMakesTheThirdWait() async throws {
        let limiter = SFTPTransferLimiter(limit: 2)
        try await limiter.acquire("a")
        try await limiter.acquire("a")
        // Another server has its own slots.
        try await limiter.acquire("b")

        var started = false
        let third = Task { try await limiter.acquire("a"); started = true }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(started)

        limiter.release("a")
        try await third.value
        XCTAssertTrue(started)
    }

    func testAWaitingJobCanBeCancelled() async throws {
        let limiter = SFTPTransferLimiter(limit: 1)
        try await limiter.acquire("a")
        let waiter = Task { try await limiter.acquire("a") }
        try await Task.sleep(for: .milliseconds(50))
        waiter.cancel()
        do { try await waiter.value; XCTFail("should have been cancelled") } catch { XCTAssertTrue(error is CancellationError) }
        // The cancelled waiter took no slot: the next release frees it for real.
        limiter.release("a")
        try await limiter.acquire("a")
    }

    func testTransferReasonsArePlainSentences() {
        func reason(_ stderr: String) -> String {
            RemoteFailure.transferReason(SFTPError.batchFailed(status: 1, output: "", stderr: stderr))
        }
        XCTAssertEqual(reason("dest open \"/srv/a\": Permission denied"), "Permission denied on the server.")
        XCTAssertEqual(reason("remote open(\"/srv/a\"): No such file or directory"), "The file no longer exists on the server.")
        XCTAssertEqual(reason("Connection closed"), "Connection lost.")
        XCTAssertEqual(reason("Write failed: Broken pipe"), "Connection lost.")
        XCTAssertEqual(reason("ssh: connect to host h port 22: Operation timed out"), "The server didn’t answer in time.")
        XCTAssertEqual(reason("write remote \"/srv/a\": No space left on device"), "The server is out of space.")
        XCTAssertEqual(reason("something ssh never said before"), "The transfer couldn’t be completed.")
    }
}
#endif
