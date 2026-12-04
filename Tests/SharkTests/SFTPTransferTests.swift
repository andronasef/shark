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

    /// Tracer for drag and drop: the one drop path that every pane, row and path segment uses.
    func testDropUploadsIntoRemotePane() async throws {
        let bytes = Data((0..<4000).map { UInt8($0 % 241) })
        let local = scratch.appendingPathComponent("dropped.txt")
        try bytes.write(to: local)
        let dest = try serverFolder("drop-dest")
        let nav = NavigationState(initialURL: location(dest.path).url)
        await nav.reloadCurrentDirectory()

        await nav.drop([local], into: location(dest.path).url, modifiers: [])

        XCTAssertNil(nav.operationError)
        XCTAssertEqual(try Data(contentsOf: dest.appendingPathComponent("dropped.txt")), bytes)
        XCTAssertTrue(FileManager.default.fileExists(atPath: local.path), "A drop copies by default")
    }

    func testDropInsideServerMoves() async throws {
        let dir = try serverFolder("m")
        let sub = try serverFolder("m/sub")
        try "moved".write(to: dir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        let nav = NavigationState(initialURL: location(dir.path).url)
        await nav.reloadCurrentDirectory()

        await nav.drop([location(dir.path + "/a.txt").url], into: location(sub.path).url, modifiers: [])

        XCTAssertNil(nav.operationError)
        XCTAssertEqual(try String(contentsOf: sub.appendingPathComponent("a.txt"), encoding: .utf8), "moved")
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("a.txt").path))
        // Dropping back into its own folder, or a folder into itself, is declined.
        XCTAssertFalse(nav.acceptDrop([location(sub.path + "/a.txt").url], into: location(sub.path).url))
        XCTAssertFalse(nav.acceptDrop([location(dir.path).url], into: location(sub.path).url))
    }

    // MARK: File promises (drag out to Finder)

    /// What a drop target does: ask the delegate to write the promised file, and wait for its completion handler.
    private func fulfil(_ provider: RemoteFilePromiseProvider, to url: URL) async -> Error? {
        let delegate = provider.delegate as! RemoteFilePromiseDelegate
        return await withCheckedContinuation { continuation in
            delegate.filePromiseProvider(provider, writePromiseTo: url) { continuation.resume(returning: $0) }
        }
    }

    func testPromiseDownloadsFile() async throws {
        let bytes = Data((0..<6000).map { UInt8($0 % 239) })
        let dir = try serverFolder("promise")
        try bytes.write(to: dir.appendingPathComponent("out.txt"))
        let remote = location(dir.path + "/out.txt")
        let provider = RemoteFilePromiseProvider(location: remote, isDirectory: false)
        let delegate = provider.delegate as! RemoteFilePromiseDelegate

        XCTAssertEqual(delegate.filePromiseProvider(provider, fileNameForType: provider.fileType), "out.txt")
        let types = provider.writableTypes(for: .general)
        XCTAssertTrue(types.contains(NSPasteboard.PasteboardType("org.shark.remote-item")))
        XCTAssertFalse(types.contains(.URL), "public.url would make Finder write a link instead of taking the promise")
        let wire = try XCTUnwrap(provider.pasteboardPropertyList(forType: NSPasteboard.PasteboardType("org.shark.remote-item")) as? Data)
        XCTAssertEqual(RemoteItemPayload.location(from: wire)?.url, remote.url)

        let target = scratch.appendingPathComponent("out.txt")
        let failure = await fulfil(provider, to: target)
        XCTAssertNil(failure)
        XCTAssertEqual(try Data(contentsOf: target), bytes)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("out.txt").path), "A promise never deletes the original")
    }

    func testPromiseDownloadsFolder() async throws {
        let dir = try serverFolder("promise-tree")
        let tree = try serverFolder("promise-tree/outdir/a")
        try "deep".write(to: tree.appendingPathComponent("b.txt"), atomically: true, encoding: .utf8)
        try "top".write(to: dir.appendingPathComponent("outdir/c.txt"), atomically: true, encoding: .utf8)
        let provider = RemoteFilePromiseProvider(location: location(dir.path + "/outdir"), isDirectory: true)

        let target = scratch.appendingPathComponent("outdir")
        let failure = await fulfil(provider, to: target)
        XCTAssertNil(failure)
        XCTAssertEqual(try String(contentsOf: target.appendingPathComponent("a/b.txt"), encoding: .utf8), "deep")
        XCTAssertEqual(try String(contentsOf: target.appendingPathComponent("c.txt"), encoding: .utf8), "top")
    }

    func testPromiseMissingFileCleansUp() async throws {
        let dir = try serverFolder("promise-missing")
        let provider = RemoteFilePromiseProvider(location: location(dir.path + "/gone.txt"), isDirectory: false)
        let target = scratch.appendingPathComponent("gone.txt")

        let failure = await fulfil(provider, to: target)
        XCTAssertNotNil(failure)
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        // The row says why and stays until dismissed.
        let row = try XCTUnwrap(SFTPTransfers.shared.operations.last)
        guard case .failed = row.phase else { return XCTFail("expected a failed row, got \(row.phase)") }
    }

    /// A file already at the destination is not Shark's: it is neither overwritten nor removed on failure.
    func testPromiseNeverTouchesAnExistingDestination() async throws {
        let dir = try serverFolder("promise-existing")
        try put("server", at: dir.appendingPathComponent("a.txt"))
        let target = scratch.appendingPathComponent("a.txt")
        try put("mine", at: target)

        do {
            try await SFTPTransfers.shared.fulfilPromise(location(dir.path + "/a.txt"), isDirectory: false, to: target)
            XCTFail("an existing destination must be refused")
        } catch {}
        XCTAssertEqual(read(target), "mine")
    }

    /// A drag from another app may only name a server the user already has (T-23-30).
    func testOnlyKnownServersAreAcceptedFromADrag() async throws {
        let stranger = SFTPServer(user: "x", host: "attacker.example", port: nil)
        XCTAssertFalse(SFTPConnections.shared.knows(stranger))
        try await SFTPConnections.shared.ensureConnected(fixture.server)
        XCTAssertTrue(SFTPConnections.shared.knows(fixture.server))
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

    // MARK: Name clashes

    /// Answers the collision sheet from a script and keeps the prompts it was shown.
    private final class Script: @unchecked Sendable {
        private let lock = NSLock()
        private var answers: [(CollisionChoice, Bool)]
        private var seen: [CollisionPrompt] = []
        init(_ answers: [(CollisionChoice, Bool)]) { self.answers = answers }
        var prompts: [CollisionPrompt] { lock.withLock { seen } }
        var handler: CollisionHandler { { prompt in
            let answer: (CollisionChoice, Bool) = self.lock.withLock {
                self.seen.append(prompt)
                return self.answers.isEmpty ? (.stop, false) : self.answers.removeFirst()
            }
            return (answer.0, answer.1)
        } }
    }

    private func put(_ text: String, at url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func read(_ url: URL) -> String? { try? String(contentsOf: url, encoding: .utf8) }

    func testUploadClashAsksOnceAndShowsTheServerItem() async throws {
        let dest = try serverFolder("clash-ask")
        try put("old", at: dest.appendingPathComponent("a.txt"))
        let local = scratch.appendingPathComponent("a.txt")
        try put("new text", at: local)

        let script = Script([(.skip, false)])
        let result = await SFTPTransfers.shared.run([local], to: location(dest.path).url, mode: .copy, resolve: script.handler)

        XCTAssertNil(result.error)
        XCTAssertEqual(script.prompts.count, 1)
        let prompt = try XCTUnwrap(script.prompts.first)
        XCTAssertTrue(prompt.existing.isRemote)
        XCTAssertEqual(prompt.existing.fileSize, 3, "the existing item is read from a fresh listing")
        XCTAssertFalse(prompt.incoming.isRemote)
        XCTAssertEqual(read(dest.appendingPathComponent("a.txt")), "old", "Skip leaves the server file")
    }

    func testUploadReplaceOverwritesAndKeepBothNumbers() async throws {
        let dest = try serverFolder("clash-choices")
        try put("old", at: dest.appendingPathComponent("a.txt"))
        let local = scratch.appendingPathComponent("a.txt")
        try put("replaced", at: local)

        var result = await SFTPTransfers.shared.run([local], to: location(dest.path).url, mode: .copy,
                                                    resolve: Script([(.replace, false)]).handler)
        XCTAssertNil(result.error)
        XCTAssertEqual(read(dest.appendingPathComponent("a.txt")), "replaced")

        try put("both", at: local)
        result = await SFTPTransfers.shared.run([local], to: location(dest.path).url, mode: .copy,
                                                resolve: Script([(.keepBoth, false)]).handler)
        XCTAssertNil(result.error)
        XCTAssertEqual(read(dest.appendingPathComponent("a.txt")), "replaced")
        XCTAssertEqual(read(dest.appendingPathComponent("a 2.txt")), "both")
    }

    func testStopUploadsNothingFurther() async throws {
        let dest = try serverFolder("clash-stop")
        try put("old", at: dest.appendingPathComponent("a.txt"))
        let a = scratch.appendingPathComponent("a.txt"), b = scratch.appendingPathComponent("b.txt")
        try put("A", at: a)
        try put("B", at: b)

        let result = await SFTPTransfers.shared.run([a, b], to: location(dest.path).url, mode: .copy,
                                                    resolve: Script([(.stop, false)]).handler)
        XCTAssertTrue(result.stopped)
        XCTAssertEqual(read(dest.appendingPathComponent("a.txt")), "old")
        XCTAssertFalse(FileManager.default.fileExists(atPath: dest.appendingPathComponent("b.txt").path))
    }

    func testReplaceWithApplyToAllAsksOnce() async throws {
        let dest = try serverFolder("clash-all")
        try put("old", at: dest.appendingPathComponent("a.txt"))
        try put("old", at: dest.appendingPathComponent("b.txt"))
        let a = scratch.appendingPathComponent("a.txt"), b = scratch.appendingPathComponent("b.txt")
        try put("A", at: a)
        try put("B", at: b)

        let script = Script([(.replace, true)])
        let result = await SFTPTransfers.shared.run([a, b], to: location(dest.path).url, mode: .copy, resolve: script.handler)
        XCTAssertNil(result.error)
        XCTAssertEqual(script.prompts.count, 1)
        XCTAssertTrue(script.prompts[0].mayRepeat)
        XCTAssertEqual(read(dest.appendingPathComponent("a.txt")), "A")
        XCTAssertEqual(read(dest.appendingPathComponent("b.txt")), "B")
    }

    func testMergeCombinesFoldersAndAsksAboutTheClashingChild() async throws {
        let dest = try serverFolder("clash-merge")
        try put("old x", at: dest.appendingPathComponent("f/x.txt"))
        let folder = scratch.appendingPathComponent("f")
        try put("new x", at: folder.appendingPathComponent("x.txt"))
        try put("new y", at: folder.appendingPathComponent("y.txt"))

        let script = Script([(.merge, false), (.replace, false)])
        let result = await SFTPTransfers.shared.run([folder], to: location(dest.path).url, mode: .copy, resolve: script.handler)
        XCTAssertNil(result.error)
        XCTAssertEqual(script.prompts.map(\.canMerge), [true, false])
        XCTAssertEqual(read(dest.appendingPathComponent("f/x.txt")), "new x")
        XCTAssertEqual(read(dest.appendingPathComponent("f/y.txt")), "new y")
    }

    func testMovingAMergedFolderLeavesNothingBehind() async throws {
        let dest = try serverFolder("clash-merge-move")
        try put("old", at: dest.appendingPathComponent("f/x.txt"))
        let source = try serverFolder("clash-merge-from")
        try put("n1", at: source.appendingPathComponent("f/x.txt"))
        try put("n2", at: source.appendingPathComponent("f/y.txt"))

        let script = Script([(.merge, false), (.replace, false)])
        let result = await SFTPTransfers.shared.run([location(source.appendingPathComponent("f").path).url],
                                                    to: location(dest.path).url, mode: .move, resolve: script.handler)
        XCTAssertNil(result.error)
        XCTAssertEqual(read(dest.appendingPathComponent("f/x.txt")), "n1")
        XCTAssertEqual(read(dest.appendingPathComponent("f/y.txt")), "n2")
        XCTAssertFalse(FileManager.default.fileExists(atPath: source.appendingPathComponent("f").path))
    }

    func testDownloadReplaceSendsTheMacItemToTheTrashFirst() async throws {
        let fm = FileManager.default
        let name = "sk-rep-\(UUID().uuidString.prefix(8)).txt"
        let source = try serverFolder("clash-down")
        try put("from server", at: source.appendingPathComponent(name))
        let into = scratch.appendingPathComponent("into")
        try put("local", at: into.appendingPathComponent(name))
        defer {
            if let trash = fm.urls(for: .trashDirectory, in: .userDomainMask).first {
                try? fm.removeItem(at: trash.appendingPathComponent(name))
            }
        }

        let script = Script([(.replace, false)])
        let result = await SFTPTransfers.shared.run([location(source.appendingPathComponent(name).path).url], to: into,
                                                    mode: .copy, resolve: script.handler)
        XCTAssertNil(result.error)
        XCTAssertFalse(script.prompts[0].existing.isRemote)
        XCTAssertTrue(script.prompts[0].incoming.isRemote)
        XCTAssertEqual(read(into.appendingPathComponent(name)), "from server")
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

    /// Starts an upload of `items` slow enough to stop mid-way, waits until its hidden partial is on the server,
    /// checks `whileRunning`, then presses Stop on the row.
    private func stopUploadMidway(_ items: [URL], into dest: URL, resolve: @escaping CollisionHandler,
                                  whileRunning: () throws -> Void = {}, stop: (() async -> Void)? = nil) async throws {
        let fm = FileManager.default
        await SFTPService.shared.setBandwidthLimit(40_000)
        let earlier = Set(SFTPTransfers.shared.operations.map(\.id))
        let job = Task { await SFTPTransfers.shared.run(items, to: location(dest.path).url, mode: .copy, resolve: resolve) }
        var partial = false
        for _ in 0..<100 where !partial {
            try await Task.sleep(for: .milliseconds(100))
            partial = ((try? fm.contentsOfDirectory(atPath: dest.path)) ?? []).contains { $0.hasSuffix(".shark-partial") }
        }
        XCTAssertTrue(partial, "the upload goes to a hidden temporary name")
        try whileRunning()
        let row = try XCTUnwrap(SFTPTransfers.shared.operations.first { $0.kind == .upload && !earlier.contains($0.id) })
        if let stop { await stop() } else { row.cancel() }
        let result = await job.value
        XCTAssertTrue(result.stopped)
    }

    /// Replace keeps the server's item until the new one has arrived whole: a stopped upload loses neither.
    func testStoppedReplaceKeepsTheServerItem() async throws {
        let dest = try serverFolder("replace-stop")
        try put("old", at: dest.appendingPathComponent("a.txt"))
        let local = scratch.appendingPathComponent("a.txt")
        try Data(count: 20 * 1024 * 1024).write(to: local)

        try await stopUploadMidway([local], into: dest, resolve: Script([(.replace, false)]).handler) {
            XCTAssertEqual(read(dest.appendingPathComponent("a.txt")), "old")
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dest.path), ["a.txt"])
        XCTAssertEqual(read(dest.appendingPathComponent("a.txt")), "old")
    }

    /// A stopped folder upload leaves nothing under the folder's name, and no hidden partial either.
    func testStoppedFolderUploadLeavesNothing() async throws {
        let dest = try serverFolder("folder-stop")
        let folder = scratch.appendingPathComponent("tree")
        try put("small", at: folder.appendingPathComponent("a.txt"))
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try Data(count: 20 * 1024 * 1024).write(to: folder.appendingPathComponent("sub/big.bin"))

        try await stopUploadMidway([folder], into: dest, resolve: Script([]).handler)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dest.path), [])
    }

    /// Quitting stops a running upload, waits for it to remove its partial, then closes the connection.
    func testShutDownStopsTransfersAndClosesTheMaster() async throws {
        let dest = try serverFolder("quit")
        let local = scratch.appendingPathComponent("big.bin")
        try Data(count: 20 * 1024 * 1024).write(to: local)
        SFTPConnections.shared.states[fixture.server] = .connected
        defer { SFTPConnections.shared.states[fixture.server] = nil }

        try await stopUploadMidway([local], into: dest, resolve: Script([]).handler, stop: {
            XCTAssertGreaterThan(SFTPTransfers.shared.unfinishedCount, 0)
            await SFTPConnections.shared.shutDown()
        })
        XCTAssertEqual(SFTPTransfers.shared.unfinishedCount, 0)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dest.path), [])
        let alive = await SFTPService.shared.isAlive(fixture.server)
        XCTAssertFalse(alive)
    }

    /// Replacing a folder with a file, and a file with a folder, still ends with just the new item.
    func testReplaceAcrossKinds() async throws {
        let dest = try serverFolder("replace-kinds")
        try put("inside", at: dest.appendingPathComponent("x/inner.txt"))
        try put("plain", at: dest.appendingPathComponent("y"))
        let file = scratch.appendingPathComponent("x")
        try put("now a file", at: file)
        let folder = scratch.appendingPathComponent("y")
        try put("now a folder", at: folder.appendingPathComponent("f.txt"))

        let result = await SFTPTransfers.shared.run([file, folder], to: location(dest.path).url, mode: .copy,
                                                    resolve: Script([(.replace, true)]).handler)
        XCTAssertNil(result.error)
        XCTAssertEqual(read(dest.appendingPathComponent("x")), "now a file")
        XCTAssertEqual(read(dest.appendingPathComponent("y/f.txt")), "now a folder")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dest.path).sorted(), ["x", "y"])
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
