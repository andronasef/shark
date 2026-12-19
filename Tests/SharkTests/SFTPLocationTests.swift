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

    /// A location that cannot be written back as an sftp URL is refused, and `url` is never a file URL.
    func testLocationsNeverTurnIntoLocalFiles() throws {
        XCTAssertNil(SFTPLocation(url: try XCTUnwrap(URL(string: "sftp://[::1]/tmp"))))
        XCTAssertNil(SFTPLocation(url: try XCTUnwrap(URL(string: "sftp://-oProxyCommand=x/tmp"))))
        let relative = SFTPLocation(server: SFTPServer(user: nil, host: "h", port: nil), path: "etc")
        XCTAssertEqual(relative.path, "/etc")
        XCTAssertEqual(relative.url.scheme, "sftp")
        XCTAssertFalse(SFTPLocation(server: SFTPServer(user: nil, host: "::1", port: nil), path: "/etc").url.isFileURL)
        let spaced = try XCTUnwrap(SFTPLocation(url: try XCTUnwrap(URL(string: "sftp://alice@h/a%20b"))))
        XCTAssertEqual(SFTPLocation(url: spaced.url), spaced)
    }

    /// An sftp link dragged in from another app may only name a server the user already has (T-23-30).
    @MainActor
    func testDroppedLinkMustNameAKnownServer() async throws {
        let known = SFTPServer(user: "alice", host: "known.example", port: nil)
        SFTPConnections.shared.states[known] = .connected
        defer { SFTPConnections.shared.states[known] = nil }

        let file = URL(fileURLWithPath: "/tmp/x")
        let accepted = try await DroppedURL.accepting(file)
        XCTAssertEqual(accepted.url, file)
        let ours = try await DroppedURL.accepting(try XCTUnwrap(URL(string: "sftp://alice@known.example:22/srv/a")))
        XCTAssertEqual(ours.url, SFTPLocation(server: known, path: "/srv/a").url)
        for text in ["sftp://evil.example/etc/passwd", "sftp://[::1]/etc"] {
            do {
                _ = try await DroppedURL.accepting(try XCTUnwrap(URL(string: text)))
                XCTFail("\(text) must be refused")
            } catch {}
        }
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

    /// The master idles for an hour, once, and the rest of the argv is unchanged in shape.
    func testMasterArgumentsKeepTheConnectionForAnHour() throws {
        let server = SFTPServer(user: "u", host: "h", port: 2222)
        let args = SFTPService.masterArguments(server: server, controlPath: "/tmp/x", extraOptions: [])
        let index = try XCTUnwrap(args.firstIndex(of: "ControlPersist=1h"))
        XCTAssertEqual(args[index - 1], "-o")
        XCTAssertEqual(args.filter { $0.hasPrefix("ControlPersist=") }.count, 1)
        XCTAssertEqual(args[try XCTUnwrap(args.firstIndex(of: "-p")) + 1], "2222")
        XCTAssertEqual(Array(args.suffix(2)), ["--", "u@h"])
    }

    func testControlPathStaysWithinTheSocketLimit() {
        let server = SFTPServer(user: String(repeating: "u", count: 60), host: String(repeating: "h", count: 200), port: 65535)
        let path = SFTPControlPath.path(for: server, in: SFTPControlPath.userTempDirectory() + "/sk-abc123")
        XCTAssertLessThanOrEqual(path.utf8.count, SFTPControlPath.maxLength)
        XCTAssertNotEqual(path, SFTPControlPath.path(for: SFTPServer(user: "u", host: "h", port: nil), in: SFTPControlPath.userTempDirectory() + "/sk-abc123"))
    }
}
#endif
