#if Sparkle
import XCTest
import os
@testable import Shark

/// Records every prompt ssh sends through the helper and answers from a closure.
final class StubAskpassHandler: AskpassHandling, @unchecked Sendable {
    private struct State { var prompts: [String] = []; var finishes: [Bool] = [] }
    private let state = OSAllocatedUnfairLock(initialState: State())
    private let respond: @Sendable (String) -> AskpassReply

    init(_ respond: @escaping @Sendable (String) -> AskpassReply) { self.respond = respond }

    var prompts: [String] { state.withLock { $0.prompts } }
    var finished: [Bool] { state.withLock { $0.finishes } }

    func answer(_ request: AskpassRequest) async -> AskpassReply {
        state.withLock { $0.prompts.append(request.prompt) }
        return respond(request.prompt)
    }

    func finish(attempt: String, server: SFTPServer, succeeded: Bool) async {
        state.withLock { $0.finishes.append(succeeded) }
    }
}

/// ssh asks, Shark's own binary answers, against a throwaway local sshd. Needs the built helper at
/// `.build/debug/Shark` (run `swift build` first) and `/usr/sbin/sshd`.
@MainActor
final class AskpassIntegrationTests: XCTestCase {
    private var fixture: ThrowawaySSHD?

    override func tearDown() async throws {
        await SFTPService.shared.setAskpassHandler(nil)
        await SFTPService.shared.setExtraOptions([])
        if let fixture {
            await SFTPService.shared.disconnect(fixture.server)
            await SFTPService.shared.removeControlDirectory()
            fixture.stop()
        }
        fixture = nil
    }

    private func start(seedKnownHosts: Bool = true, passphrase: String? = nil,
                       handler: StubAskpassHandler) async throws -> ThrowawaySSHD {
        let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let helper = packageRoot.appendingPathComponent(".build/debug/Shark").path
        guard FileManager.default.isExecutableFile(atPath: helper) else { throw XCTSkip("build the helper first: \(helper)") }
        let sshd = try ThrowawaySSHD.start(seedKnownHosts: seedKnownHosts, clientKeyPassphrase: passphrase)
        fixture = sshd
        await SFTPService.shared.setExtraOptions(sshd.clientOptions)
        await SFTPService.shared.setAskpassExecutable(helper)
        await SFTPService.shared.setAskpassHandler(handler)
        return sshd
    }

    func testPassphraseKeyConnectsThroughHelper() async throws {
        let handler = StubAskpassHandler { _ in AskpassReply(reply: "s3cret", cancel: false) }
        let sshd = try await start(passphrase: "s3cret", handler: handler)
        let dir = sshd.root.appendingPathComponent("served-folder")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try "a".write(to: dir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)

        let items = try await SFTPService.shared.list(SFTPLocation(server: sshd.server, path: dir.path).url, showHidden: true)
        XCTAssertEqual(items.map(\.name), ["a.txt"])
        XCTAssertEqual(handler.prompts.count, 1, "prompts: \(handler.prompts)")
        XCTAssertTrue(handler.prompts.first?.hasPrefix("Enter passphrase for") == true, "prompts: \(handler.prompts)")
        XCTAssertEqual(handler.finished, [true])
        print("ASKPASS-PROMPTS passphrase: \(handler.prompts)")
    }

    func testCancelEndsAttempt() async throws {
        let handler = StubAskpassHandler { _ in .cancelled }
        let sshd = try await start(passphrase: "s3cret", handler: handler)

        let started = Date()
        do {
            try await SFTPService.shared.ensureConnected(sshd.server)
            XCTFail("a cancelled prompt must not connect")
        } catch {
            XCTAssertTrue(error is SFTPError, "\(error)")
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 20)
        XCTAssertEqual(handler.prompts.count, 1, "prompts: \(handler.prompts)")
        XCTAssertEqual(handler.finished, [false])
        print("ASKPASS-PROMPTS cancel: \(handler.prompts)")
    }

    func testUnknownHostKeyTrustWritesKnownHosts() async throws {
        let handler = StubAskpassHandler { prompt in
            if case .hostKey = AskpassClassifier.classify(prompt) { return AskpassReply(reply: "yes", cancel: false) }
            return .cancelled
        }
        let sshd = try await start(seedKnownHosts: false, handler: handler)

        try await SFTPService.shared.ensureConnected(sshd.server)
        XCTAssertEqual(handler.prompts.count, 1, "prompts: \(handler.prompts)")
        guard case .hostKey(let type, let fingerprint) = AskpassClassifier.classify(handler.prompts[0]) else {
            return XCTFail("not a host key prompt: \(handler.prompts)")
        }
        XCTAssertEqual(type, "ED25519")
        XCTAssertEqual(fingerprint, sshd.hostKeyFingerprint)
        let knownHosts = try String(contentsOf: sshd.knownHostsURL, encoding: .utf8)
        XCTAssertTrue(knownHosts.contains("[127.0.0.1]:\(sshd.port)"), knownHosts)
        print("ASKPASS-PROMPTS hostkey: \(handler.prompts)")
    }

    func testChangedHostKeyIsRefused() async throws {
        let handler = StubAskpassHandler { _ in AskpassReply(reply: "yes", cancel: false) }
        let sshd = try await start(handler: handler)
        try sshd.poisonKnownHosts()

        do {
            try await SFTPService.shared.ensureConnected(sshd.server)
            XCTFail("a changed host key must not connect")
        } catch SFTPError.connectFailed(_, let stderr) {
            XCTAssertTrue(stderr.contains("REMOTE HOST IDENTIFICATION HAS CHANGED"), stderr)
        }
        XCTAssertTrue(handler.prompts.isEmpty, "ssh refused before asking anything: \(handler.prompts)")
    }
}
/// The socket itself, without ssh: a helper that is slow to write still gets its answer.
final class AskpassServerSocketTests: XCTestCase {
    func testSlowWriterIsAnswered() throws {
        let path = SFTPControlPath.userTempDirectory() + "/ap-\(UUID().uuidString.prefix(8)).sock"
        let handler = StubAskpassHandler { _ in AskpassReply(reply: "ok", cancel: false) }
        let server = try AskpassServer(path: path, handler: handler)
        defer { server.stop() }
        server.register(token: "tok", attempt: "a1", server: SFTPServer(user: nil, host: "h", port: nil))

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        defer { close(fd) }
        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            Array(path.utf8CString).withUnsafeBytes { raw.copyMemory(from: $0) }
        }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        XCTAssertEqual(connected, 0)
        // The server reads before anything has arrived.
        Thread.sleep(forTimeInterval: 0.1)
        var payload = try JSONEncoder().encode(AskpassRequest(token: "tok", server: "", attempt: "", prompt: "Password: "))
        payload.append(0x0A)
        XCTAssertEqual(payload.withUnsafeBytes { write(fd, $0.baseAddress!, $0.count) }, payload.count)

        var reply = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while !reply.contains(0x0A) {
            let count = read(fd, &buffer, buffer.count)
            if count <= 0 { break }
            reply.append(contentsOf: buffer[0..<count])
        }
        let decoded = try JSONDecoder().decode(AskpassReply.self, from: reply.prefix { $0 != 0x0A })
        XCTAssertFalse(decoded.cancel)
        XCTAssertEqual(decoded.reply, "ok")
    }
}
#endif
