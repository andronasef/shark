#if Sparkle
import AppKit
import QuickLookUI
import XCTest
@testable import Shark

/// Whether the server's copy moved on: minute resolution and size, nothing else.
@MainActor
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

    private func entry(isDirectory: Bool, size: Int64) -> FileItem {
        FileItem(url: URL(fileURLWithPath: "/x"), name: "x", isDirectory: isDirectory, fileSize: size)
    }

    func testRemotePreviewDecision() {
        XCTAssertEqual(RemotePreviewDecision.decide(nil), .ignore)
        XCTAssertEqual(RemotePreviewDecision.decide(entry(isDirectory: true, size: 10)), .ignore)
        XCTAssertEqual(RemotePreviewDecision.decide(entry(isDirectory: false, size: 50_000_000)), .download)
        XCTAssertEqual(RemotePreviewDecision.decide(entry(isDirectory: false, size: 50_000_001)), .tooLarge)
    }

    func testQuitPromptNamesHowManyFilesAreUnsent() {
        XCTAssertNil(RemoteEditCache.quitPrompt(pending: 0))
        let one = RemoteEditCache.quitPrompt(pending: 1)
        XCTAssertEqual(one?.title, L10n.text("Quit with unsent changes?"))
        XCTAssertEqual(one?.body, "1 file you edited hasn’t been uploaded to the server. If you quit now, the change is lost.")
        XCTAssertEqual(RemoteEditCache.quitPrompt(pending: 3)?.body,
                       "3 files you edited haven’t been uploaded to the server. If you quit now, the changes are lost.")
    }

    /// Running transfers ask too; unsent edits come first, since an edit's upload is itself a transfer.
    func testQuitPromptNamesRunningTransfers() {
        let one = RemoteEditCache.quitPrompt(pending: 0, transfers: 1)
        XCTAssertEqual(one?.title, "Quit while transfers are running?")
        XCTAssertEqual(one?.body, "1 transfer hasn’t finished. If you quit now, it stops before it’s done.")
        XCTAssertEqual(RemoteEditCache.quitPrompt(pending: 0, transfers: 2)?.body,
                       "2 transfers haven’t finished. If you quit now, they stop before they’re done.")
        XCTAssertEqual(RemoteEditCache.quitPrompt(pending: 1, transfers: 1)?.title, "Quit with unsent changes?")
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
        RemoteEditCache.shared.confirmConflict = { _ in false }
        for row in SFTPTransfers.shared.operations { row.dismiss() }
        if let fixture {
            SFTPConnections.shared.states[fixture.server] = nil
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
        let uploadedNotice = L10n.format("Uploaded “%@”", L10n.literal("note.txt"))
        XCTAssertNotEqual(SFTPTransfers.shared.notice, uploadedNotice)
        XCTAssertEqual(try String(contentsOf: server, encoding: .utf8), "old bytes\n")

        try Data("new bytes, a little longer\n".utf8).write(to: copy)
        let uploaded = await waitUntil { (try? String(contentsOf: server, encoding: .utf8)) == "new bytes, a little longer\n" }
        XCTAssertTrue(uploaded)
        let notice = await waitUntil { SFTPTransfers.shared.notice == uploadedNotice }
        XCTAssertTrue(notice)
    }

    func testPrepareRemoteDownloadsPreviewCopy() async throws {
        let (_, location) = try serverFile("pic.txt", "preview bytes\n")
        let title = L10n.format("Preparing preview of “%@”", L10n.literal("pic.txt"))
        let job = Task { @MainActor in try await QuickLookCoordinator.shared.prepareRemote([location.url]) }
        let sawRow = await waitUntil { SFTPTransfers.shared.operations.contains { $0.control.title == title } }
        let copies = try await job.value
        let copy = try XCTUnwrap(copies.first)

        XCTAssertTrue(sawRow) // a finished row stays 1.5 s, so the poll sees it
        XCTAssertEqual(copies.count, 1)
        XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), "preview bytes\n")
        let folder = try RemoteEditCache.shared.previewFolder().deletingLastPathComponent().path
        XCTAssertTrue(copy.path.hasPrefix(folder))
    }

    func testPrepareRemoteSkipsFolders() async throws {
        let (server, small) = try serverFile("small.txt", "0123456789")
        let folder = SFTPLocation(server: fixture.server, path: server.deletingLastPathComponent().appendingPathComponent("sub").path)
        try FileManager.default.createDirectory(atPath: folder.path, withIntermediateDirectories: true)
        let copies = try await QuickLookCoordinator.shared.prepareRemote([folder.url, small.url])
        XCTAssertEqual(copies.map(\.lastPathComponent), ["small.txt"])
    }

    func testPrepareRemoteRefusesBigFileAndSaysSo() async throws {
        let (server, big) = try serverFile("big.bin", "")
        let handle = try FileHandle(forWritingTo: server)
        try handle.truncate(atOffset: 60_000_000)
        try handle.close()
        SFTPTransfers.shared.post(notice: "stale", seconds: 0.1)

        let copies = try await QuickLookCoordinator.shared.prepareRemote([big.url])

        XCTAssertTrue(copies.isEmpty)
        XCTAssertEqual(SFTPTransfers.shared.notice, "Too large to preview (over 50 MB). Open it to view.")
        XCTAssertFalse(SFTPTransfers.shared.operations.contains { $0.control.title.contains("big.bin") })
    }

    /// A link is judged by its target: one to a big file or a folder is not fetched, one to a small file is.
    func testPrepareRemoteJudgesLinksByTheirTarget() async throws {
        let (server, _) = try serverFile("huge.bin", "")
        let handle = try FileHandle(forWritingTo: server)
        try handle.truncate(atOffset: 60_000_000)
        try handle.close()
        let dir = server.deletingLastPathComponent()
        try Data("small\n".utf8).write(to: dir.appendingPathComponent("small.txt"))
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("folder"), withIntermediateDirectories: true)
        let fm = FileManager.default
        try fm.createSymbolicLink(atPath: dir.appendingPathComponent("to-huge").path, withDestinationPath: "huge.bin")
        try fm.createSymbolicLink(atPath: dir.appendingPathComponent("to-folder").path, withDestinationPath: "folder")
        try fm.createSymbolicLink(atPath: dir.appendingPathComponent("to-small").path, withDestinationPath: "small.txt")
        func link(_ name: String) -> URL { SFTPLocation(server: fixture.server, path: dir.appendingPathComponent(name).path).url }

        let refused = try await QuickLookCoordinator.shared.prepareRemote([link("to-huge"), link("to-folder")])
        XCTAssertTrue(refused.isEmpty)
        XCTAssertEqual(SFTPTransfers.shared.notice, "Too large to preview (over 50 MB). Open it to view.")

        let copies = try await QuickLookCoordinator.shared.prepareRemote([link("to-small")])
        XCTAssertEqual(copies.count, 1)
        XCTAssertEqual(try String(contentsOf: try XCTUnwrap(copies.first), encoding: .utf8), "small\n")
    }

    /// Fills the server's two transfer slots so a preview download waits in the queue, then runs `body`.
    private func withQueuedPreview(_ location: SFTPLocation, _ body: () async throws -> Void) async throws {
        let transfers = SFTPTransfers.shared
        let key = "\(fixture.server.destination):\(fixture.server.effectivePort)"
        try await transfers.limiter.acquire(key)
        try await transfers.limiter.acquire(key)
        defer { transfers.limiter.release(key); transfers.limiter.release(key) }

        let title = L10n.format("Preparing preview of “%@”", L10n.literal(location.path.split(separator: "/").last.map(String.init) ?? ""))
        QuickLookCoordinator.shared.toggleQuickLook(for: [location.url])
        let queued = await waitUntil { transfers.operations.contains { $0.control.title == title } }
        XCTAssertTrue(queued)
        XCTAssertTrue(QuickLookCoordinator.shared.isPreparing)
        try await body()
        let stopped = await waitUntil { !QuickLookCoordinator.shared.isPreparing }
        XCTAssertTrue(stopped)
        XCTAssertFalse(transfers.operations.contains { $0.control.title == title })
        XCTAssertTrue(QuickLookCoordinator.shared.previewURLs.isEmpty)
        XCTAssertFalse(QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible)
    }

    func testSpaceAgainCancelsAPreviewDownload() async throws {
        let (_, location) = try serverFile("wait.txt", "x")
        try await withQueuedPreview(location) { QuickLookCoordinator.shared.toggleQuickLook(for: [location.url]) }
    }

    func testEscCancelsAPreviewDownload() async throws {
        let (_, location) = try serverFile("esc.txt", "x")
        try await withQueuedPreview(location) {
            let esc = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                                     windowNumber: 0, context: nil, characters: "\u{1b}",
                                                     charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
            NSApplication.shared.sendEvent(esc)
        }
    }

    func testOpeningAgainFetchesTheServersCurrentBytes() async throws {
        let (server, location) = try serverFile("again.txt", "one\n")
        let first = try await open(location)
        XCTAssertEqual(try String(contentsOf: first, encoding: .utf8), "one\n")

        try Data("two, changed elsewhere\n".utf8).write(to: server)
        let second = try await open(location)
        XCTAssertEqual(try String(contentsOf: second, encoding: .utf8), "two, changed elsewhere\n")
    }

    /// Two opens of one file share a single fetch, and both get the copy.
    func testOpeningTwiceAtOnceSharesOneFetch() async throws {
        let (_, location) = try serverFile("twice.txt", "bytes\n")
        func opening() -> Task<URL, Error> {
            Task { @MainActor in
                var opened: URL?
                try await RemoteEditCache.shared.open(location) { opened = $0 }
                return try XCTUnwrap(opened)
            }
        }
        let first = opening(), second = opening()
        let (a, b) = try await (first.value, second.value)
        XCTAssertEqual(a, b)
        XCTAssertEqual(try String(contentsOf: a, encoding: .utf8), "bytes\n")
    }

    /// A save made while the file is being fetched again is not overwritten by the server's bytes.
    func testASaveDuringARefetchIsKept() async throws {
        let (server, location) = try serverFile("refetch.bin", "")
        try Data(count: 4 * 1024 * 1024).write(to: server)
        let copy = try await open(location)
        await SFTPService.shared.setBandwidthLimit(8_000)
        defer { Task { await SFTPService.shared.setBandwidthLimit(nil) } }

        let reopen = Task { @MainActor in try await RemoteEditCache.shared.open(location) { _ in } }
        let staging = copy.deletingLastPathComponent().appendingPathComponent(".fetching")
        let fetching = await waitUntil(10) { FileManager.default.fileExists(atPath: staging.path) }
        XCTAssertTrue(fetching)
        try Data("my edit\n".utf8).write(to: copy)
        _ = try await reopen.value
        XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), "my edit\n")
    }

    private var notUploadedRows: [TransferOperation] { SFTPTransfers.shared.operations.filter(\.isNotUploaded) }

    /// Keep Server Copy leaves the server alone and asks again at the next save; Overwrite uploads, then stops asking.
    func testConflictKeepAndOverwrite() async throws {
        let (server, location) = try serverFile("c.txt", "mine\n")
        let copy = try await open(location)
        // Someone else changes it (a different size) after it was opened.
        try Data("theirs, and longer\n".utf8).write(to: server)

        var asked: [String] = []
        var answers = [false, true]
        RemoteEditCache.shared.confirmConflict = { name in asked.append(name); return answers.removeFirst() }

        try Data("my first edit\n".utf8).write(to: copy)
        let firstAsk = await waitUntil { asked.count == 1 }
        XCTAssertTrue(firstAsk)
        let settled = await waitUntil { !SFTPTransfers.shared.operations.contains { $0.kind == .upload } }
        XCTAssertTrue(settled)
        XCTAssertEqual(try String(contentsOf: server, encoding: .utf8), "theirs, and longer\n")
        XCTAssertTrue(notUploadedRows.isEmpty)
        // The kept edit exists only on this Mac, so quitting would lose it: the quit alert counts it.
        XCTAssertEqual(RemoteEditCache.shared.pendingCount, 1)

        try Data("my second edit, kept\n".utf8).write(to: copy)
        let secondAsk = await waitUntil { asked.count == 2 }
        XCTAssertTrue(secondAsk)
        let overwritten = await waitUntil { (try? String(contentsOf: server, encoding: .utf8)) == "my second edit, kept\n" }
        XCTAssertTrue(overwritten)
        XCTAssertEqual(asked, ["c.txt", "c.txt"])

        // The baseline moved with the upload, so the next save goes straight through.
        let done = await waitUntil { RemoteEditCache.shared.pendingCount == 0 }
        XCTAssertTrue(done)
        try Data("a third edit\n".utf8).write(to: copy)
        let third = await waitUntil { (try? String(contentsOf: server, encoding: .utf8)) == "a third edit\n" }
        XCTAssertTrue(third)
        XCTAssertEqual(asked.count, 2)
    }

    /// An upload that cannot run waits as a Not uploaded row and goes by itself once the server is back.
    func testNotUploadedRetriesOnReconnect() async throws {
        let (server, location) = try serverFile("r.txt", "before\n")
        let copy = try await open(location)
        await SFTPService.shared.disconnect(fixture.server)
        fixture.stopListening()

        try Data("edited offline\n".utf8).write(to: copy)
        let shown = await waitUntil(10) { !notUploadedRows.isEmpty }
        XCTAssertTrue(shown)
        XCTAssertEqual(notUploadedRows.first?.phase, .notUploaded(L10n.text("Connection lost.")))
        XCTAssertEqual(RemoteEditCache.shared.pendingCount, 1)
        XCTAssertEqual(try String(contentsOf: server, encoding: .utf8), "before\n")

        try fixture.restart()
        try await SFTPConnections.shared.ensureConnected(fixture.server)
        let sent = await waitUntil(10) { (try? String(contentsOf: server, encoding: .utf8)) == "edited offline\n" }
        XCTAssertTrue(sent)
        let cleared = await waitUntil { notUploadedRows.isEmpty && RemoteEditCache.shared.pendingCount == 0 }
        XCTAssertTrue(cleared)
    }

    /// A stopped save leaves the server file whole (no truncated copy), and Retry is not taken for someone
    /// else's change, so it uploads without a conflict alert.
    func testStoppedSaveKeepsTheServerFileAndRetriesWithoutAConflict() async throws {
        let (server, location) = try serverFile("big.txt", "server\n")
        let copy = try await open(location)
        var asked = 0
        RemoteEditCache.shared.confirmConflict = { _ in asked += 1; return false }
        await SFTPService.shared.setBandwidthLimit(40_000)
        defer { Task { await SFTPService.shared.setBandwidthLimit(nil) } }

        let edit = Data(repeating: 0x61, count: 4 * 1024 * 1024)
        try edit.write(to: copy)
        let dir = server.deletingLastPathComponent()
        let partial = await waitUntil(10) {
            ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).contains { $0.hasSuffix(".shark-partial") }
        }
        XCTAssertTrue(partial)
        XCTAssertEqual(try String(contentsOf: server, encoding: .utf8), "server\n")
        let row = try XCTUnwrap(SFTPTransfers.shared.operations.first { $0.kind == .upload && $0.phase == .running })
        row.cancel()

        let stopped = await waitUntil(10) { !notUploadedRows.isEmpty }
        XCTAssertTrue(stopped)
        let cleaned = await waitUntil { (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) == ["big.txt"] }
        XCTAssertTrue(cleaned)
        XCTAssertEqual(try String(contentsOf: server, encoding: .utf8), "server\n")

        await SFTPService.shared.setBandwidthLimit(nil)
        notUploadedRows.first?.retry?()
        let sent = await waitUntil(10) { (try? Data(contentsOf: server)) == edit }
        XCTAssertTrue(sent)
        XCTAssertEqual(asked, 0)
    }

    /// Saving a file opened through a server link writes through the link, which stays a link.
    func testSavingThroughALinkKeepsTheLink() async throws {
        let (target, _) = try serverFile("target.txt", "before\n")
        let link = target.deletingLastPathComponent().appendingPathComponent("link.txt")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let copy = try await open(SFTPLocation(server: fixture.server, path: link.path))

        try Data("after\n".utf8).write(to: copy)
        let sent = await waitUntil { (try? String(contentsOf: target, encoding: .utf8)) == "after\n" }
        XCTAssertTrue(sent)
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: link.path), target.path)
    }

    /// Discard asks first; once answered it removes the copy and the row, and never touches the server.
    func testDiscardRemovesCopy() async throws {
        let (server, location) = try serverFile("d.txt", "server bytes\n")
        let copy = try await open(location)
        await SFTPService.shared.disconnect(fixture.server)
        fixture.stopListening()
        try Data("local edit\n".utf8).write(to: copy)
        let shown = await waitUntil(10) { !notUploadedRows.isEmpty }
        XCTAssertTrue(shown)
        let row = try XCTUnwrap(notUploadedRows.first)

        RemoteEditCache.shared.confirmDiscard = { _ in false }
        row.discard?()
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertEqual(notUploadedRows.count, 1)

        RemoteEditCache.shared.confirmDiscard = { _ in true }
        row.discard?()
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertTrue(notUploadedRows.isEmpty)
        XCTAssertEqual(RemoteEditCache.shared.pendingCount, 0)
        XCTAssertEqual(try String(contentsOf: server, encoding: .utf8), "server bytes\n")
    }

    func testClearRemovesCache() async throws {
        let (_, location) = try serverFile("z.txt", "bytes\n")
        let copy = try await open(location)
        let root = copy.deletingLastPathComponent().deletingLastPathComponent()
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.path))

        RemoteEditCache.shared.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
        XCTAssertEqual(RemoteEditCache.shared.pendingCount, 0)
    }
}
#endif
