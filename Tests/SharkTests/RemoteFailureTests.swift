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
}
#endif
