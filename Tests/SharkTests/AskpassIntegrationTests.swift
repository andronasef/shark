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
#endif
