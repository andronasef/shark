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
            await SFTPService.shared.setBandwidthLimit(nil)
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

    /// SFTP-02: the Inspector describes a server item from its listing alone (name, size, mode, modified).
    func testInspectorMetadataFromListing() async throws {
        let fm = FileManager.default
        let dir = fixture.root.appendingPathComponent("meta")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("a.txt")
        try Data(repeating: 0x61, count: 1234).write(to: file)
        try fm.setAttributes([.posixPermissions: 0o640], ofItemAtPath: file.path)

        let nav = NavigationState(initialURL: location(dir.path).url)
        await nav.reloadCurrentDirectory()
        let item = try XCTUnwrap(nav.items.first { $0.name == "a.txt" })
        let meta = FileMetadata(remote: item)

        XCTAssertEqual(meta.name, "a.txt")
        XCTAssertEqual(meta.fileSize, 1234)
        XCTAssertEqual(meta.octalPermissions, "0640")
        XCTAssertEqual(meta.symbolicPermissions, "-rw-r-----")
        XCTAssertFalse(meta.isDirectory)
        XCTAssertNil(meta.dateCreated)
        XCTAssertNil(meta.dateAccessed)
        // The listing has minute resolution.
        let realMTime = try XCTUnwrap(fm.attributesOfItem(atPath: file.path)[.modificationDate] as? Date)
        XCTAssertLessThan(abs(try XCTUnwrap(meta.dateModified).timeIntervalSince(realMTime)), 120)
    }

    /// Open in Terminal: the ssh argv runs a shell in exactly the folder, over the open master, even for a
    /// name with quotes, spaces and `$` (T-23-19).
    func testTerminalArgumentsOpenShellInFolder() async throws {
        let dir = fixture.root.appendingPathComponent("term dir 'q' $x")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try await SFTPService.shared.ensureConnected(fixture.server)

        let arguments = try await SFTPService.shared.terminalArguments(for: location(dir.path))
        let outURL = FileManager.default.temporaryDirectory.appendingPathComponent("term-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: outURL.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: outURL) }
        let out = try FileHandle(forWritingTo: outURL)
        // No tty: ssh warns about the pseudo-terminal, and the login shell reads `pwd` from stdin.
        let status = try await ProcessRunner.run("/usr/bin/ssh", arguments, standardOutput: out,
                                                 standardError: .nullDevice, standardInput: Data("pwd\n".utf8))
        try out.close()
        XCTAssertEqual(status, 0)
        let printed = try String(contentsOf: outURL, encoding: .utf8)
        XCTAssertTrue(printed.contains("term dir 'q' $x"), printed)
    }

    /// SFTP-02: a link to a folder opens on the server, and Up, Back and Forward land on the same URLs as before.
    func testSymlinkedFolderOpensAndUpReturns() async throws {
        let fm = FileManager.default
        let dir = fixture.root.appendingPathComponent("nav")
        try fm.createDirectory(at: dir.appendingPathComponent("real"), withIntermediateDirectories: true)
        try "x".write(to: dir.appendingPathComponent("real/inside.txt"), atomically: true, encoding: .utf8)
        try fm.createSymbolicLink(at: dir.appendingPathComponent("link"), withDestinationURL: dir.appendingPathComponent("real"))
        try "f".write(to: dir.appendingPathComponent("plain.txt"), atomically: true, encoding: .utf8)

        let start = location(dir.path).url
        let nav = NavigationState(initialURL: start)
        await nav.reloadCurrentDirectory()
        let link = try XCTUnwrap(nav.items.first { $0.name == "link" })
        XCTAssertTrue(link.isSymlink)
        XCTAssertTrue(link.isRemote)

        // A link to a file is not a folder: nothing navigates.
        let plain = try XCTUnwrap(nav.items.first { $0.name == "plain.txt" })
        let opensPlain = await nav.openRemoteSymlink(plain)
        XCTAssertFalse(opensPlain)
        XCTAssertEqual(nav.currentURL, start)

        let opened = await nav.openRemoteSymlink(link)
        XCTAssertTrue(opened)
        XCTAssertTrue(nav.currentURL.path.hasSuffix("/nav/link"), nav.currentURL.path)
        await nav.reloadCurrentDirectory()
        XCTAssertNil(nav.remoteFailure)
        XCTAssertEqual(nav.items.map(\.name), ["inside.txt"])

        XCTAssertTrue(nav.canGoUp)
        nav.goUp()
        XCTAssertEqual(nav.currentURL, start)
        XCTAssertFalse(nav.currentURL.absoluteString.hasSuffix("/"))
        nav.goBack()
        XCTAssertTrue(nav.currentURL.path.hasSuffix("/nav/link"))
        nav.goForward()
        XCTAssertEqual(nav.currentURL, start)
    }

    /// The path bar chevron on a server folder lists the server's folders, and only folders.
    func testSubfolderMenuListsRemoteFolders() async throws {
        let fm = FileManager.default
        let dir = fixture.root.appendingPathComponent("menu")
        try fm.createDirectory(at: dir.appendingPathComponent("b dir"), withIntermediateDirectories: true)
        try fm.createDirectory(at: dir.appendingPathComponent("a dir"), withIntermediateDirectories: true)
        try "x".write(to: dir.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)

        var opened: URL?
        let builder = SubfolderMenuBuilder { url, _ in opened = url }
        let menu = builder.buildMenu(for: location(dir.path).url)
        await builder.loadContents(of: menu)
        XCTAssertEqual(menu.items.map(\.title), ["a dir", "b dir"])
        let item = try XCTUnwrap(menu.items.first)
        builder.activate(try XCTUnwrap(item.representedObject as? URL), modifiers: [])
        XCTAssertEqual(opened, location(dir.path).appending("a dir").url)
    }

    func testOpenServerListsHome() async throws {
        let workspace = WorkspaceState()
        let before = workspace.tabs.count
        workspace.openServer(fixture.server, path: nil)
        XCTAssertEqual(workspace.tabs.count, before + 1)
        let nav = workspace.activeNavigationState
        XCTAssertEqual(nav.currentURL.scheme, "sftp")
        XCTAssertTrue(try XCTUnwrap(SFTPLocation(url: nav.currentURL)).isHome)

        await nav.reloadCurrentDirectory()
        XCTAssertNil(nav.errorMessage)
        let home = try await SFTPService.shared.homePath(fixture.server)
        XCTAssertEqual(SFTPLocation(url: nav.currentURL)?.path, home)
        XCTAssertEqual(nav.pathInputText, SFTPLocation(server: fixture.server, path: home).displayPath)
        XCTAssertTrue(nav.backStack.isEmpty)
    }

    /// SFTP-05: a server that stops answering shows Connection Lost in the pane, and Reconnect lists the same folder again.
    func testDroppedServerShowsStateAndReconnects() async throws {
        let dir = fixture.root.appendingPathComponent("drop")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try "a".write(to: dir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)

        let nav = NavigationState(initialURL: location(dir.path).url)
        await nav.reloadCurrentDirectory()
        XCTAssertNil(nav.remoteFailure)
        XCTAssertEqual(nav.items.map(\.name), ["a.txt"])
        XCTAssertEqual(SFTPConnections.shared.state(for: fixture.server), .connected)

        await SFTPService.shared.disconnect(fixture.server)
        fixture.stopListening()
        await nav.reloadCurrentDirectory()
        XCTAssertEqual(nav.remoteFailure, .connectionLost)
        XCTAssertNil(nav.errorMessage)
        XCTAssertTrue(nav.items.isEmpty)
        XCTAssertEqual(SFTPConnections.shared.state(for: fixture.server), .failed(.connectionLost))

        try fixture.restart()
        nav.reconnect()
        let deadline = Date().addingTimeInterval(10)
        while nav.items.isEmpty, Date() < deadline { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertNil(nav.remoteFailure)
        XCTAssertEqual(nav.items.map(\.name), ["a.txt"])
        XCTAssertEqual(SFTPLocation(url: nav.currentURL)?.path, dir.path)
        XCTAssertEqual(SFTPConnections.shared.state(for: fixture.server), .connected)
    }

    /// A listener that accepts and never speaks keeps ssh waiting for the banner, like a stuck connect.
    private func silentListener() throws -> (fd: Int32, port: Int) {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        addr.sin_port = 0
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        XCTAssertEqual(bound, 0)
        XCTAssertEqual(listen(fd, 4), 0)
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &len) }
        }
        return (fd, Int(UInt16(bigEndian: addr.sin_port)))
    }

    /// Cancel on the Connecting state stops ssh and leaves the pane on Not Connected, not on an error.
    func testCancelConnectingStopsAStuckConnect() async throws {
        let (fd, port) = try silentListener()
        defer { close(fd) }
        let server = SFTPServer(user: NSUserName(), host: "127.0.0.1", port: port)
        let nav = NavigationState(initialURL: SFTPLocation(server: server, path: "/").url)
        let load = Task { await nav.reloadCurrentDirectory() }
        let deadline = Date().addingTimeInterval(5)
        while SFTPConnections.shared.state(for: server) != .connecting, Date() < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(SFTPConnections.shared.state(for: server), .connecting)

        nav.cancelConnecting()
        await load.value
        XCTAssertEqual(nav.remoteFailure, .notConnected)
        XCTAssertEqual(SFTPConnections.shared.state(for: server), .disconnected(byUser: false))
        XCTAssertNil(nav.errorMessage)
    }

    /// Disconnect leaves the pane on Disconnected: a reload does not quietly bring the server back, Reconnect does.
    /// SFTP-05, T-23-37: Disconnect asks while an upload runs; Cancel changes nothing, Disconnect stops the upload and removes its half file.
    func testDisconnectCancelsTransfers() async throws {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("sk-disc-\(UUID().uuidString.prefix(8))")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }
        let big = scratch.appendingPathComponent("big.bin")
        try Data(count: 20 * 1024 * 1024).write(to: big)
        let dest = fixture.root.appendingPathComponent("up")
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)
        // The upload runs under a hidden temporary name until it is whole.
        let uploading = { ((try? fm.contentsOfDirectory(atPath: dest.path)) ?? []).contains { $0.hasSuffix(".shark-partial") } }
        // About 5 MB/s, so the upload is still running when the disconnect lands.
        await SFTPService.shared.setBandwidthLimit(40_000)

        let transfers = SFTPTransfers.shared
        FileClipboardService.shared.copy([big])
        let nav = NavigationState(initialURL: location(dest.path).url)
        let paste = Task { await nav.paste() }
        for _ in 0..<100 where !(transfers.hasRunning(on: fixture.server) && uploading()) {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertTrue(transfers.hasRunning(on: fixture.server), "no upload was running")
        XCTAssertTrue(uploading(), "nothing reached the server yet")

        // Saying no leaves the upload and the connection alone.
        var asked = 0
        let declined = await SFTPConnections.shared.disconnect(fixture.server) { _ in asked += 1; return false }
        XCTAssertFalse(declined)
        XCTAssertEqual(asked, 1)
        XCTAssertTrue(transfers.hasRunning(on: fixture.server))
        XCTAssertNotEqual(SFTPConnections.shared.state(for: fixture.server), .disconnected(byUser: true))

        let done = await SFTPConnections.shared.disconnect(fixture.server) { _ in asked += 1; return true }
        XCTAssertTrue(done)
        XCTAssertEqual(asked, 2)
        await paste.value

        XCTAssertFalse(transfers.hasRunning(on: fixture.server))
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: dest.path), [], "a half-written file was left on the server")
        XCTAssertEqual(SFTPConnections.shared.state(for: fixture.server), .disconnected(byUser: true))
        // With nothing running there is nothing to ask.
        let again = await SFTPConnections.shared.disconnect(fixture.server) { _ in asked += 1; return false }
        XCTAssertTrue(again)
        XCTAssertEqual(asked, 2)
        FileClipboardService.shared.clear()
    }

    /// A pane reloading while Disconnect is still closing things (a cancelled paste does) must not reconnect.
    func testReloadDuringDisconnectStaysDisconnected() async throws {
        let dir = fixture.root.appendingPathComponent("race")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let nav = NavigationState(initialURL: location(dir.path).url)
        await nav.reloadCurrentDirectory()
        XCTAssertEqual(SFTPConnections.shared.state(for: fixture.server), .connected)

        let server = fixture.server
        let disconnecting = Task { await SFTPConnections.shared.disconnect(server) }
        await Task.yield()
        for _ in 0..<5 { await nav.reloadCurrentDirectory() }
        _ = await disconnecting.value
        await nav.reloadCurrentDirectory()

        XCTAssertEqual(SFTPConnections.shared.state(for: server), .disconnected(byUser: true))
        let alive = await SFTPService.shared.isAlive(server)
        XCTAssertFalse(alive, "the reload opened the connection again")
    }

    func testDisconnectedPaneStaysUntilReconnect() async throws {
        let dir = fixture.root.appendingPathComponent("disc")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try "a".write(to: dir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        let nav = NavigationState(initialURL: location(dir.path).url)
        await nav.reloadCurrentDirectory()
        XCTAssertEqual(nav.items.count, 1)

        await SFTPConnections.shared.disconnect(fixture.server)
        XCTAssertTrue(nav.remoteDisconnected)
        await nav.reloadCurrentDirectory()
        XCTAssertTrue(nav.items.isEmpty)
        XCTAssertNil(nav.remoteFailure)
        let alive = await SFTPService.shared.isAlive(fixture.server)
        XCTAssertFalse(alive)

        nav.reconnect()
        let deadline = Date().addingTimeInterval(10)
        while nav.items.isEmpty, Date() < deadline { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertFalse(nav.remoteDisconnected)
        XCTAssertEqual(nav.items.map(\.name), ["a.txt"])
    }

    // MARK: Helpers

    private let fm = FileManager.default

    private func makeDir(_ name: String) throws -> URL {
        let dir = fixture.root.appendingPathComponent(name)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func batch(_ lines: [String]) async throws -> String {
        try await SFTPService.shared.runBatch(lines, on: fixture.server)
    }

    private func q(_ url: URL) throws -> String { try SFTPBatch.quote(url.path) }

    private func names(_ dir: URL) -> [String] { ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).sorted() }

    // MARK: Quoting (A2)

    func testQuoteIsExactlyDoubleQuotesWithBackslashAndQuoteEscaped() throws {
        XCTAssertEqual(try SFTPBatch.quote("/a b/c"), "\"/a b/c\"")
        XCTAssertEqual(try SFTPBatch.quote("/q\"x"), "\"/q\\\"x\"")
        XCTAssertEqual(try SFTPBatch.quote("/back\\slash"), "\"/back\\\\slash\"")
        // Glob characters stay as they are: probed, sftp does not expand them inside double quotes.
        XCTAssertEqual(try SFTPBatch.quote("/f*[a]?"), "\"/f*[a]?\"")
        for bad in ["/a\nrm /", "/a\rb", "/a\r\nrm /x", "/a\u{0}b"] {
            XCTAssertThrowsError(try SFTPBatch.quote(bad)) { XCTAssertEqual($0 as? SFTPError, .unsafePath) }
        }
    }

    /// A2: names with spaces, quotes and glob characters list, and `rm` removes only the named file.
    func testQuotingAndGlobNames() async throws {
        let dir = try makeDir("glob")
        let odd = ["f*", "fa", "fb", "q\"uote", "sp ace", "br[a]cket", "brA", "qu?", "quX", "back\\slash"]
        for name in odd { try "x".write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8) }

        let listed = try await SFTPService.shared.list(location(dir.path).url, showHidden: true)
        XCTAssertEqual(listed.map(\.name).sorted(), odd.sorted())

        for victim in ["f*", "br[a]cket", "qu?"] {
            _ = try await batch(["rm " + (try SFTPBatch.quote(dir.appendingPathComponent(victim).path))])
        }
        XCTAssertEqual(names(dir), ["back\\slash", "brA", "fa", "fb", "q\"uote", "quX", "sp ace"])

        // With no file of that literal name, a quoted glob pattern matches nothing: it fails, it never expands.
        do {
            _ = try await batch(["rm " + (try SFTPBatch.quote(dir.appendingPathComponent("f*").path))])
            XCTFail("rm of a missing literal name should fail")
        } catch {
            XCTAssertTrue(error is SFTPError)
        }
        XCTAssertEqual(names(dir), ["back\\slash", "brA", "fa", "fb", "q\"uote", "quX", "sp ace"])

        _ = try await batch(["rename \(try q(dir.appendingPathComponent("sp ace"))) \(try q(dir.appendingPathComponent("sp*ace")))",
                             "mkdir \(try q(dir.appendingPathComponent("new [dir]")))"])
        XCTAssertTrue(names(dir).contains("sp*ace"))
        XCTAssertTrue(names(dir).contains("new [dir]"))
        _ = try await batch(["rmdir \(try q(dir.appendingPathComponent("new [dir]")))"])
        XCTAssertFalse(names(dir).contains("new [dir]"))

        // sftp unescapes "\\" to one backslash for every command, not only the globbing ones.
        _ = try await batch(["rename \(try q(dir.appendingPathComponent("back\\slash"))) \(try q(dir.appendingPathComponent("new\\name")))",
                             "mkdir \(try q(dir.appendingPathComponent("dir\\one")))"])
        XCTAssertTrue(names(dir).contains("new\\name"))
        XCTAssertTrue(names(dir).contains("dir\\one"))
        _ = try await batch(["rm \(try q(dir.appendingPathComponent("new\\name")))",
                             "rmdir \(try q(dir.appendingPathComponent("dir\\one")))"])
        XCTAssertFalse(names(dir).contains { $0.contains("\\") })
    }

    func testNewlineInAPathNeverReachesTheBatch() async throws {
        let dir = try makeDir("inject")
        let victim = dir.appendingPathComponent("keep.txt")
        try "x".write(to: victim, atomically: true, encoding: .utf8)
        var location = location(dir.path)
        location.path += "/a\nrm \(victim.path)"
        do {
            _ = try await SFTPService.shared.list(location.url, showHidden: true)
            XCTFail("a path with a newline must be refused")
        } catch {
            XCTAssertEqual(error as? SFTPError, .unsafePath)
        }
        XCTAssertTrue(fm.fileExists(atPath: victim.path))
    }

    // MARK: Transfers (A1, A3, A4)

    /// A1: `put -r -p` and `get -r -p` keep modes and mtimes.
    func testRecursivePreserve() async throws {
        let src = try makeDir("preserve-src")
        let stamp = Date(timeIntervalSince1970: 1_577_934_245) // 2020-01-02 03:04:05 UTC
        let tree = src.appendingPathComponent("tree")
        try fm.createDirectory(at: tree.appendingPathComponent("sub"), withIntermediateDirectories: true)
        let file = tree.appendingPathComponent("sub/run.sh")
        try "echo".write(to: file, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o751, .modificationDate: stamp], ofItemAtPath: file.path)
        try fm.setAttributes([.posixPermissions: 0o750, .modificationDate: stamp], ofItemAtPath: tree.appendingPathComponent("sub").path)

        let up = try makeDir("preserve-up")
        _ = try await batch(["put -r -p \(try q(tree)) \(try q(up))"])
        let uploaded = up.appendingPathComponent("tree/sub/run.sh")
        let upAttrs = try fm.attributesOfItem(atPath: uploaded.path)
        XCTAssertEqual(upAttrs[.posixPermissions] as? Int, 0o751)
        XCTAssertEqual((upAttrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0, stamp.timeIntervalSince1970, accuracy: 1)
        let upDir = try fm.attributesOfItem(atPath: up.appendingPathComponent("tree/sub").path)
        print("PROBE A1 put -r -p: file mode \(String(upAttrs[.posixPermissions] as? Int ?? 0, radix: 8)), folder mode \(String(upDir[.posixPermissions] as? Int ?? 0, radix: 8)), folder mtime kept: \((upDir[.modificationDate] as? Date)?.timeIntervalSince1970 == stamp.timeIntervalSince1970)")

        let down = try makeDir("preserve-down")
        _ = try await batch(["get -r -p \(try q(up.appendingPathComponent("tree"))) \(try q(down))"])
        let downAttrs = try fm.attributesOfItem(atPath: down.appendingPathComponent("tree/sub/run.sh").path)
        XCTAssertEqual(downAttrs[.posixPermissions] as? Int, 0o751)
        XCTAssertEqual((downAttrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0, stamp.timeIntervalSince1970, accuracy: 1)
        let downDir = try fm.attributesOfItem(atPath: down.appendingPathComponent("tree/sub").path)
        print("PROBE A1 get -r -p: file mode \(String(downAttrs[.posixPermissions] as? Int ?? 0, radix: 8)), folder mode \(String(downDir[.posixPermissions] as? Int ?? 0, radix: 8)), folder mtime kept: \((downDir[.modificationDate] as? Date)?.timeIntervalSince1970 == stamp.timeIntervalSince1970)")
    }

    /// A3: putting over a read-only remote file fails with text the UI can show.
    func testReadOnlyOverwriteError() async throws {
        let dir = try makeDir("readonly")
        let target = dir.appendingPathComponent("locked.txt")
        try "old".write(to: target, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o444], ofItemAtPath: target.path)
        let local = try makeDir("readonly-src").appendingPathComponent("locked.txt")
        try "new".write(to: local, atomically: true, encoding: .utf8)
        do {
            _ = try await batch(["put \(try q(local)) \(try q(target))"])
            XCTFail("put over a read-only file should fail")
        } catch SFTPError.batchFailed(let status, let output, let stderr) {
            print("PROBE A3 put over read-only: status \(status), stderr [\(stderr.trimmingCharacters(in: .whitespacesAndNewlines))], stdout tail [\(output.suffix(120))]")
            XCTAssertNotEqual(status, 0)
            XCTAssertFalse(stderr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "old")
    }

    /// A4: a download's destination file grows while it runs, so its size can drive a progress bar.
    func testDownloadSizePolling() async throws {
        let dir = try makeDir("poll")
        let big = dir.appendingPathComponent("big.bin")
        try Data(count: 20 * 1024 * 1024).write(to: big)
        let dest = try makeDir("poll-dest")
        let server = fixture.server
        try await SFTPService.shared.ensureConnected(server)
        let control = try await SFTPService.shared.controlPath(for: server)
        // -l 160000 caps the copy near 20 MB/s so it lasts about a second.
        let args = ["-b", "-", "-l", "160000", "-o", "ControlPath=\(control)", "-o", "ControlMaster=no", "-o", "BatchMode=yes"]
            + fixture.clientOptions + ["-P", String(fixture.port), "--", server.destination]
        let target = dest.appendingPathComponent("big.bin")
        let transfer = Task {
            try await ProcessRunner.run("/usr/bin/sftp", args, standardOutput: .nullDevice, standardError: .nullDevice,
                                        standardInput: Data("get \(try q(big)) \(try q(dest))\n".utf8))
        }
        var sizes: [Int] = []
        while sizes.count < 400 {
            if let size = (try? fm.attributesOfItem(atPath: target.path))?[.size] as? Int { sizes.append(size) }
            if let last = sizes.last, last >= 20 * 1024 * 1024 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        let status = try await transfer.value
        XCTAssertEqual(status, 0)
        let partial = sizes.filter { $0 > 0 && $0 < 20 * 1024 * 1024 }
        print("PROBE A4 polled sizes: \(sizes.count) samples, \(partial.count) partial, first partial \(partial.first ?? -1), max \(sizes.max() ?? -1)")
        XCTAssertGreaterThanOrEqual(partial.count, 1, "the destination grew before the copy finished")
        XCTAssertEqual((try fm.attributesOfItem(atPath: target.path))[.size] as? Int, 20 * 1024 * 1024)
    }

    // MARK: Connection

    func testReconnectAfterExit() async throws {
        let dir = try makeDir("reconnect")
        try "x".write(to: dir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        let service = SFTPService.shared
        _ = try await service.list(location(dir.path).url, showHidden: true)
        let alive = await service.isAlive(fixture.server)
        XCTAssertTrue(alive)
        await service.disconnect(fixture.server)
        let dead = await service.isAlive(fixture.server)
        XCTAssertFalse(dead)
        let again = try await service.list(location(dir.path).url, showHidden: true)
        XCTAssertEqual(again.map(\.name), ["a.txt"])
        let revived = await service.isAlive(fixture.server)
        XCTAssertTrue(revived)
    }

    /// A master a batch started on its own is still closed by quit.
    func testDisconnectAllClosesAMasterNoPaneStarted() async throws {
        let dir = try makeDir("disconnect-all")
        let service = SFTPService.shared
        _ = try await service.list(location(dir.path).url, showHidden: true)
        let alive = await service.isAlive(fixture.server)
        XCTAssertTrue(alive)
        await service.disconnectAll()
        let dead = await service.isAlive(fixture.server)
        XCTAssertFalse(dead)
    }

    func testOneMasterPerServerUnderConcurrentCalls() async throws {
        let dir = try makeDir("concurrent")
        try "x".write(to: dir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        let url = location(dir.path).url
        await SFTPService.shared.disconnect(fixture.server)
        try await withThrowingTaskGroup(of: Int.self) { group in
            for _ in 0..<6 { group.addTask { try await SFTPService.shared.list(url, showHidden: true).count } }
            for try await count in group { XCTAssertEqual(count, 1) }
        }
        let control = try await SFTPService.shared.controlPath(for: fixture.server)
        XCTAssertLessThanOrEqual(control.utf8.count, SFTPControlPath.maxLength)
        let attrs = try fm.attributesOfItem(atPath: (control as NSString).deletingLastPathComponent)
        XCTAssertEqual(attrs[.posixPermissions] as? Int, 0o700)
    }

    func testHomeAndSymlinkResolution() async throws {
        let service = SFTPService.shared
        let home = try await service.homePath(fixture.server)
        XCTAssertEqual(home, NSHomeDirectory())

        let dir = try makeDir("links")
        let folder = dir.appendingPathComponent("folder")
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try "x".write(to: dir.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
        try fm.createSymbolicLink(atPath: dir.appendingPathComponent("to-folder").path, withDestinationPath: folder.path)
        try fm.createSymbolicLink(atPath: dir.appendingPathComponent("to-file").path,
                                  withDestinationPath: dir.appendingPathComponent("file.txt").path)
        let linkToFolder = try await service.isDirectory(location(dir.appendingPathComponent("to-folder").path))
        let linkToFile = try await service.isDirectory(location(dir.appendingPathComponent("to-file").path))
        let missing = try await service.isDirectory(location(dir.appendingPathComponent("nope").path))
        let plainFolder = try await service.isDirectory(location(folder.path))
        XCTAssertTrue(linkToFolder)
        XCTAssertFalse(linkToFile)
        XCTAssertFalse(missing)
        XCTAssertTrue(plainFolder)

        let items = try await service.list(location(dir.path).url, showHidden: true)
        XCTAssertEqual(items.first { $0.name == "to-folder" }?.isSymlink, true)
        XCTAssertEqual(items.first { $0.name == "folder" }?.isDirectory, true)

        // The home location has no path: listing it resolves the home folder first.
        let homeItems = try await service.list(SFTPLocation(server: fixture.server, path: "").url, showHidden: true)
        XCTAssertTrue(homeItems.allSatisfy { $0.url.path.hasPrefix(home + "/") })
    }

    // MARK: Rename, New Folder, Delete (23-09)

    func testRenameRemoteFile() async throws {
        let dir = fixture.root.appendingPathComponent("ren")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try "a".write(to: dir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        FileUndoService.shared.clear()

        let nav = NavigationState(initialURL: location(dir.path).url)
        await nav.reloadCurrentDirectory()
        let old = try XCTUnwrap(nav.items.first { $0.name == "a.txt" }).url
        await nav.commitRename(url: old, newName: "b.txt")

        XCTAssertNil(nav.operationError)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("b.txt").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("a.txt").path))
        XCTAssertTrue(nav.items.map(\.name).contains("b.txt"))
        XCTAssertFalse(FileUndoService.shared.canUndo)
    }

    func testRenameRefusesTakenName() async throws {
        let dir = fixture.root.appendingPathComponent("ren2")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try "c-bytes".write(to: dir.appendingPathComponent("c.txt"), atomically: true, encoding: .utf8)
        try "d-bytes".write(to: dir.appendingPathComponent("d.txt"), atomically: true, encoding: .utf8)

        let nav = NavigationState(initialURL: location(dir.path).url)
        await nav.reloadCurrentDirectory()
        let old = try XCTUnwrap(nav.items.first { $0.name == "c.txt" }).url
        await nav.commitRename(url: old, newName: "d.txt")

        XCTAssertTrue(try XCTUnwrap(nav.operationError).contains("already exists"))
        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("c.txt"), encoding: .utf8), "c-bytes")
        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("d.txt"), encoding: .utf8), "d-bytes")
    }

    /// posix-rename would replace a file that appeared since the caller last looked; `rename` checks right before.
    func testServiceRenameNeverReplacesUnlessAsked() async throws {
        let dir = try makeDir("ren3")
        try "a-bytes".write(to: dir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        try "b-bytes".write(to: dir.appendingPathComponent("b.txt"), atomically: true, encoding: .utf8)
        let a = location(dir.appendingPathComponent("a.txt").path), b = location(dir.appendingPathComponent("b.txt").path)

        do {
            try await SFTPService.shared.rename(a, to: b)
            XCTFail("a taken name must be refused")
        } catch {
            XCTAssertEqual(error as? FileOperationError, .alreadyExists("b.txt"))
        }
        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("b.txt"), encoding: .utf8), "b-bytes")

        try await SFTPService.shared.rename(a, to: b, replacing: true)
        XCTAssertEqual(names(dir), ["b.txt"])
        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("b.txt"), encoding: .utf8), "a-bytes")
    }

    func testNewFolderOnServer() async throws {
        let dir = fixture.root.appendingPathComponent("mk")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        FileUndoService.shared.clear()

        let nav = NavigationState(initialURL: location(dir.path).url)
        await nav.reloadCurrentDirectory()
        let first = try await nav.createRemoteFolder(named: "new")
        let second = try await nav.createRemoteFolder(named: "new")

        XCTAssertEqual(SFTPLocation(url: first)?.path, dir.path + "/new")
        XCTAssertEqual(SFTPLocation(url: second)?.path, dir.path + "/new 1")
        var isDir: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("new 1").path, isDirectory: &isDir) && isDir.boolValue)

        do {
            _ = try await nav.createRemoteFolder(named: "a/b")
            XCTFail("a name with a slash must be refused")
        } catch let error as FileOperationError {
            guard case .invalidName = error else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted(), ["new", "new 1"])
        XCTAssertFalse(FileUndoService.shared.canUndo)

        await nav.reloadCurrentDirectory()
        XCTAssertTrue(nav.items.map(\.name).contains("new 1"))
    }

    func testDeletePermanentlyNeverFollowsLinks() async throws {
        let fm = FileManager.default
        let outside = fixture.root.appendingPathComponent("outside")
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        try "keep".write(to: outside.appendingPathComponent("precious.txt"), atomically: true, encoding: .utf8)
        let folder = fixture.root.appendingPathComponent("del/f")
        try fm.createDirectory(at: folder.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try "x".write(to: folder.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
        try "y".write(to: folder.appendingPathComponent("sub/inner.txt"), atomically: true, encoding: .utf8)
        try fm.createSymbolicLink(at: folder.appendingPathComponent("link"), withDestinationURL: outside)
        FileUndoService.shared.clear()

        let nav = NavigationState(initialURL: location(fixture.root.appendingPathComponent("del").path).url)
        await nav.reloadCurrentDirectory()
        nav.selectedItemIDs = [try XCTUnwrap(nav.items.first { $0.name == "f" }).url]

        // Cancel is the default: nothing happens.
        var asked: (String, String)?
        await nav.deleteSelectedPermanently(confirm: { asked = ($0, $1); return false })
        XCTAssertEqual(try XCTUnwrap(asked).0.filter { $0 != "\u{2068}" && $0 != "\u{2069}" }, "Delete “f” permanently?")
        XCTAssertTrue(fm.fileExists(atPath: folder.appendingPathComponent("sub/inner.txt").path))
        XCTAssertTrue(nav.items.map(\.name).contains("f"))

        await nav.deleteSelectedPermanently(confirm: { _, _ in true })
        XCTAssertNil(nav.operationError)
        XCTAssertFalse(fm.fileExists(atPath: folder.path))
        XCTAssertFalse(nav.items.map(\.name).contains("f"))
        // The folder the link pointed at is untouched.
        XCTAssertEqual(try String(contentsOf: outside.appendingPathComponent("precious.txt"), encoding: .utf8), "keep")
        XCTAssertFalse(FileUndoService.shared.canUndo)
    }

    /// UI-SPEC backstop: a 100,000-entry folder lists completely through one `ls -la`.
    /// Slow to set up, so it runs only with SHARK_LARGE_SFTP=1.
    func testLargeFolderListing() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SHARK_LARGE_SFTP"] == "1", "Set SHARK_LARGE_SFTP=1 to run the 100k-entry listing")
        let count = 100_000
        let dir = fixture.root.appendingPathComponent("large")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for i in 0..<count {
            XCTAssertTrue(FileManager.default.createFile(atPath: dir.appendingPathComponent("f\(i).txt").path, contents: nil))
        }

        let started = Date()
        let nav = NavigationState(initialURL: location(dir.path).url)
        await nav.reloadCurrentDirectory()
        let elapsed = Date().timeIntervalSince(started)
        print("SHARK_LARGE_SFTP: listed \(nav.items.count) entries in \(String(format: "%.2f", elapsed)) s")

        XCTAssertNil(nav.errorMessage)
        XCTAssertFalse(nav.isLoading)
        XCTAssertEqual(nav.items.count, count)
    }
}
#endif
