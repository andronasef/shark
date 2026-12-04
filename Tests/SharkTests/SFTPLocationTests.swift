#if Sparkle
import XCTest
@testable import Shark

final class SFTPLocationTests: XCTestCase {
    private func parsed(_ text: String) throws -> SFTPAddress.Parsed {
        try SFTPAddress.parse(text).get()
    }

    func testParsesTheFullURLForm() throws {
        let p = try parsed("sftp://alice@example.com:2222/var/www")
        XCTAssertEqual(p.server, SFTPServer(user: "alice", host: "example.com", port: 2222))
        XCTAssertEqual(p.path, "/var/www")
        XCTAssertFalse(p.droppedPassword)
        XCTAssertEqual(try parsed(" SFTP://alice@example.com ").server.host, "example.com")
    }

    /// A server saved as `host:22` is the one a pane opened from `sftp://host` is on.
    func testPort22AndNoPortAreTheSameServer() throws {
        let explicit = try parsed("sftp://alice@example.com:22/srv").server
        let implicit = try parsed("alice@example.com").server
        XCTAssertEqual(explicit, implicit)
        XCTAssertEqual(Set([explicit, implicit]).count, 1)
        XCTAssertEqual(SFTPLocation(url: SFTPLocation(server: explicit, path: "/srv").url)?.server, explicit)
        XCTAssertNotEqual(explicit, SFTPServer(user: "alice", host: "example.com", port: 2222))
    }

    func testParsesUserAtHostAndAlias() throws {
        let p = try parsed("alice@example.com")
        XCTAssertEqual(p.server, SFTPServer(user: "alice", host: "example.com", port: nil))
        XCTAssertNil(p.path)
        let alias = try parsed("web1")
        XCTAssertEqual(alias.server, SFTPServer(user: nil, host: "web1", port: nil))
        XCTAssertNil(alias.path)
    }

    func testAPasswordIsDroppedAndNeverReachesTheURL() throws {
        let p = try parsed("sftp://alice:secret@example.com/")
        XCTAssertTrue(p.droppedPassword)
        XCTAssertEqual(p.server.user, "alice")
        let url = SFTPLocation(server: p.server, path: p.path ?? "").url
        XCTAssertFalse(url.absoluteString.contains("secret"))
    }

    func testRejectsBadPortsAndEmptyInput() {
        for bad in ["sftp://h:0/", "sftp://h:65536/", "sftp://h:abc/", "sftp://h:/"] {
            XCTAssertEqual(SFTPAddress.parse(bad).mapError { $0 }, .failure(.badPort), bad)
        }
        XCTAssertEqual(SFTPAddress.parse("").mapError { $0 }, .failure(.empty))
        XCTAssertEqual(SFTPAddress.parse("   ").mapError { $0 }, .failure(.empty))
    }

    func testRejectsAddressesThatCouldBecomeSSHOptionsOrBatchLines() {
        let bad = ["-oProxyCommand=x", "sftp://-oProxyCommand=x/", "-x@host", "alice@-host", "sftp://-x@host/",
                   "sftp://ho st/", "al ice@host", "sftp://host/a%0Ab", "sftp://host/a%00b", "alice@host:22",
                   "smb://nas/share", "https://example.com", "a@b@c", "sftp:///path", "alice@"]
        for text in bad {
            XCTAssertEqual(SFTPAddress.parse(text).mapError { $0 }, .failure(.invalid), text)
        }
    }

    func testCanonicalURLRoundTripsAwkwardPaths() throws {
        let server = SFTPServer(user: "alice", host: "example.com", port: 2222)
        for path in ["/a b/ünï", "/a#b", "/what?", "/100%", "/plain", "/"] {
            let location = SFTPLocation(server: server, path: path)
            XCTAssertEqual(SFTPLocation(url: location.url), location, path)
        }
        XCTAssertEqual(SFTPLocation(server: server, path: "/a/b/").path, "/a/b")
        XCTAssertEqual(SFTPLocation(server: server, path: "/a/b/"), SFTPLocation(server: server, path: "/a/b"))
        let standard = SFTPLocation(server: SFTPServer(user: "u", host: "h", port: 22), path: "/x")
        XCTAssertEqual(standard.url.absoluteString, "sftp://u@h/x")
        XCTAssertEqual(SFTPLocation(url: URL(string: "sftp://u@h")!)?.isHome, true)
        XCTAssertNil(SFTPLocation(url: URL(string: "https://u@h/x")!))
    }

    func testControlPathStaysWithinTheSocketLimit() {
        let server = SFTPServer(user: String(repeating: "u", count: 60), host: String(repeating: "h", count: 200), port: 65535)
        let path = SFTPControlPath.path(for: server, in: SFTPControlPath.userTempDirectory() + "/sk-abc123")
        XCTAssertLessThanOrEqual(path.utf8.count, SFTPControlPath.maxLength)
        XCTAssertNotEqual(path, SFTPControlPath.path(for: SFTPServer(user: "u", host: "h", port: nil), in: SFTPControlPath.userTempDirectory() + "/sk-abc123"))
    }
}
#endif
