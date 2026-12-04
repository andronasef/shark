#if Sparkle
import XCTest
@testable import Shark

/// The strings are the real ones OpenSSH 10 and sftp print (probed in 23-01, 23-03 and 23-04).
final class RemoteFailureTests: XCTestCase {
    private let server = SFTPServer(user: "alice", host: "example.com", port: nil)

    private func connect(_ stderr: String) -> SFTPError { .connectFailed(status: 255, stderr: stderr) }
    private func batch(_ output: String = "", stderr: String = "") -> SFTPError {
        .batchFailed(status: 1, output: output, stderr: stderr)
    }
    private func classify(_ error: Error, wasConnected: Bool = false, server: SFTPServer? = nil) -> RemoteFailure {
        RemoteFailure.classify(error, server: server ?? self.server, wasConnected: wasConnected)
    }

    func testConnectionRefusedIsRefusedOrLostWhenItWasConnected() {
        let text = "ssh: connect to host 127.0.0.1 port 1: Connection refused"
        let local = SFTPServer(user: nil, host: "127.0.0.1", port: 1)
        XCTAssertEqual(classify(connect(text), server: local), .refused(port: 1))
        XCTAssertEqual(classify(connect(text), wasConnected: true, server: local), .connectionLost)
    }

    func testUnknownNameIsNotFound() {
        let text = "ssh: Could not resolve hostname nohost.invalid: nodename nor servname provided, or not known"
        XCTAssertEqual(classify(connect(text)), .notFound)
    }

    func testTimeouts() {
        XCTAssertEqual(classify(connect("ssh: connect to host 10.255.255.1 port 22: Operation timed out")), .timeout)
        XCTAssertEqual(classify(connect("Connection timed out during banner exchange")), .timeout)
    }

    func testRejectedLoginIsSignInFailed() {
        XCTAssertEqual(classify(connect("alice@host: Permission denied (publickey,keyboard-interactive).")), .signInFailed)
        XCTAssertEqual(classify(connect("Received disconnect from 10.0.0.1 port 22:2: Too many authentication failures")), .signInFailed)
    }

    func testChangedHostKeyBuildsAQuotedCommandFromTheServerNotTheText() {
        let text = """
        @@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@
        @    WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!     @
        Host key verification failed.
        """
        XCTAssertEqual(classify(connect(text)), .hostKeyChanged(command: "ssh-keygen -R 'example.com'"))
        let custom = SFTPServer(user: "alice", host: "example.com", port: 2222)
        XCTAssertEqual(classify(connect(text), server: custom), .hostKeyChanged(command: "ssh-keygen -R '[example.com]:2222'"))
        // A port of 22 is the default, so it is written the short way.
        let explicit = SFTPServer(user: nil, host: "example.com", port: 22)
        XCTAssertEqual(classify(connect(text), server: explicit), .hostKeyChanged(command: "ssh-keygen -R 'example.com'"))
        // Hostile text in the server name stays one quoted word.
        let hostile = SFTPServer(user: nil, host: "a'; rm -rf ~; '", port: nil)
        XCTAssertEqual(classify(connect(text), server: hostile),
                       .hostKeyChanged(command: "ssh-keygen -R " + "a'; rm -rf ~; '".shellQuoted))
    }

    func testChangedHostKeyBeatsEverythingElseInTheText() {
        let text = "REMOTE HOST IDENTIFICATION HAS CHANGED\nPermission denied (publickey)."
        XCTAssertEqual(classify(connect(text)), .hostKeyChanged(command: "ssh-keygen -R 'example.com'"))
    }

    func testCancelledByUserIsNotConnected() {
        XCTAssertEqual(classify(SFTPError.cancelledByUser), .notConnected)
        XCTAssertEqual(classify(SFTPError.cancelledByUser, wasConnected: true), .notConnected)
    }

    func testFolderErrorsFromTheBatch() {
        XCTAssertEqual(classify(batch(stderr: "remote readdir(\"/root\"): Permission denied")), .permissionDenied)
        XCTAssertEqual(classify(batch("Can't ls: \"/gone\" not found")), .folderMissing)
        XCTAssertEqual(classify(batch(stderr: "remote open(\"/gone\"): No such file or directory")), .folderMissing)
    }

    func testDroppedConnectionMidBatchIsConnectionLost() {
        XCTAssertEqual(classify(batch(stderr: "Connection closed")), .connectionLost)
        XCTAssertEqual(classify(batch(stderr: "client_loop: send disconnect: Broken pipe")), .connectionLost)
        XCTAssertEqual(classify(batch(stderr: "Control socket connect(/tmp/x/y): No such file or directory")), .connectionLost)
    }

    func testAnythingElseIsUnknownWithTheLastFiveNonEmptyLines() {
        let text = (1...8).map { "line \($0)" }.joined(separator: "\n\n") + "\n"
        XCTAssertEqual(classify(connect(text)), .unknown(details: ["line 4", "line 5", "line 6", "line 7", "line 8"]))
        XCTAssertEqual(classify(connect("oops")), .unknown(details: ["oops"]))
    }

    // MARK: Pane states (UI-SPEC section 6)

    private func present(_ failure: RemoteFailure) -> RemoteStatePresentation {
        RemoteStatePresentation(failure: failure, serverName: "files.example.com")
    }

    func testEveryStateHasItsSymbolTitleAndButtons() {
        let cases: [(RemoteStatePresentation, symbol: String?, title: String, actions: [RemoteStatePresentation.Action])] = [
            (.connecting(serverName: "s"), nil, "Connecting to “%@”…", [.cancel]),
            (.disconnected(serverName: "s"), "bolt.horizontal.circle", "Disconnected", [.reconnect]),
            (present(.notConnected), "bolt.horizontal.circle", "Not Connected", [.reconnect]),
            (present(.connectionLost), "wifi.exclamationmark", "Connection Lost", [.reconnect]),
            (present(.signInFailed), "lock.slash", "Couldn’t Sign In", [.reconnect]),
            (present(.timeout), "clock.badge.exclamationmark", "Server Not Responding", [.reconnect]),
            (present(.notFound), "questionmark.circle", "Server Not Found", [.reconnect]),
            (present(.refused(port: 2222)), "nosign", "Connection Refused", [.reconnect]),
            (present(.hostKeyChanged(command: "ssh-keygen -R 'x'")), "exclamationmark.shield.fill", "Host Key Changed", [.copyCommand, .tryAgain]),
            (present(.permissionDenied), "lock.shield.fill", "Permission Denied", [.goBack, .tryAgain]),
            (present(.folderMissing), "folder.badge.questionmark", "Folder Not Found", [.goUp, .tryAgain]),
            (present(.unknown(details: ["x"])), "exclamationmark.triangle.fill", "Couldn’t Connect", [.reconnect, .showDetails]),
        ]
        for (state, symbol, title, actions) in cases {
            XCTAssertEqual(state.symbol, symbol, title)
            XCTAssertEqual(state.title, title == "Connecting to “%@”…" ? L10n.format(title, L10n.literal("s")) : L10n.text(title))
            XCTAssertEqual(state.actions, actions, title)
        }
    }

    func testHostKeyChangedOffersNoReconnectAndShowsTheCommand() {
        let state = present(.hostKeyChanged(command: "ssh-keygen -R 'files.example.com'"))
        XCTAssertFalse(state.actions.contains(.reconnect))
        XCTAssertEqual(state.command, "ssh-keygen -R 'files.example.com'")
        XCTAssertEqual(state.tint, .red)
        XCTAssertEqual(present(.permissionDenied).tint, .orange)
        XCTAssertNil(present(.connectionLost).command)
    }

    func testRefusedBodyNamesTheServerAndPort() {
        let body = present(.refused(port: 2222)).message ?? ""
        XCTAssertTrue(body.contains("files.example.com"), body)
        XCTAssertTrue(body.contains("2222"), body)
    }

    func testOnlyAnUnknownFailureCarriesDetails() {
        XCTAssertEqual(present(.unknown(details: ["a", "b"])).details, ["a", "b"])
        XCTAssertTrue(present(.timeout).details.isEmpty)
    }
}
#endif
