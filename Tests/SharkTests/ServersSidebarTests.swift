#if Sparkle
import XCTest
@testable import Shark

final class ServersSidebarTests: XCTestCase {
    private let a = SFTPServer(user: "a", host: "web", port: nil)
    private let b = SFTPServer(user: "b", host: "web", port: nil)
    private let db = SFTPServer(user: nil, host: "db", port: nil)

    func testLabelsAddTheUserOnlyWhenAHostIsShared() {
        XCTAssertEqual(ServerRowLabel.labels(for: [a, b, db]), ["a@web", "b@web", "db"])
        XCTAssertEqual(ServerRowLabel.labels(for: [db]), ["db"])
    }

    func testSelectionIsExactAndInsideIsAnywhereOnTheServer() {
        let at = SFTPLocation(server: a, path: "/srv").url
        XCTAssertTrue(ServerRowLabel.isSelected(server: a, savedPath: "/srv", paneURL: at))
        XCTAssertTrue(ServerRowLabel.isInside(server: a, paneURL: at))

        let deeper = SFTPLocation(server: a, path: "/srv/www").url
        XCTAssertFalse(ServerRowLabel.isSelected(server: a, savedPath: "/srv", paneURL: deeper))
        XCTAssertTrue(ServerRowLabel.isInside(server: a, paneURL: deeper))

        // Another server on the same host, and a Mac folder, are neither.
        XCTAssertFalse(ServerRowLabel.isSelected(server: b, savedPath: "/srv", paneURL: at))
        XCTAssertFalse(ServerRowLabel.isInside(server: b, paneURL: at))
        let local = URL(fileURLWithPath: "/srv")
        XCTAssertFalse(ServerRowLabel.isSelected(server: a, savedPath: "/srv", paneURL: local))
        XCTAssertFalse(ServerRowLabel.isInside(server: a, paneURL: local))
    }

    func testTheTrailingSlotFollowsTheConnectionState() {
        XCTAssertEqual(ServerRowLabel.slot(for: .disconnected(byUser: false)), .empty)
        XCTAssertEqual(ServerRowLabel.slot(for: .disconnected(byUser: true)), .empty)
        XCTAssertEqual(ServerRowLabel.slot(for: .connecting), .spinner)
        XCTAssertEqual(ServerRowLabel.slot(for: .connected), .eject)
        XCTAssertEqual(ServerRowLabel.slot(for: .failed(.timeout)), .warning("Server Not Responding"))
        XCTAssertEqual(ServerRowLabel.slot(for: .failed(.connectionLost)), .warning("Connection Lost"))
    }

    func testOnlyADisconnectedRowIsDimmed() {
        XCTAssertTrue(ServerRowLabel.isDimmed(.disconnected(byUser: false)))
        XCTAssertFalse(ServerRowLabel.isDimmed(.connecting))
        XCTAssertFalse(ServerRowLabel.isDimmed(.connected))
        XCTAssertFalse(ServerRowLabel.isDimmed(.failed(.refused(port: 22))))
    }

    /// T-23-36: Remove from Servers forgets the entry and every secret saved for that server, and no other server's.
    @MainActor
    func testRemoveServerDeletesSecrets() throws {
        let keychain = KeychainStore(service: "Shark SFTP unit test \(UUID().uuidString)")
        let suite = "sk-servers-test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let saved = SavedServers(defaults: defaults)
        let kept = SFTPServer(user: "bob", host: "kept.example.com", port: nil)
        saved.remember(a, path: "/srv")
        saved.remember(kept, path: "")

        let password = AskpassAccount.password(server: a.askpassLabel)
        let passphrase = AskpassAccount.passphrase(keyPath: "/Users/x/.ssh/id_ed25519", server: a.askpassLabel)
        let other = AskpassAccount.password(server: kept.askpassLabel)
        defer { for account in [password, passphrase, other] { keychain.delete(account: account) } }
        try keychain.save("pw", account: password)
        try keychain.save("pp", account: passphrase)
        try keychain.save("other", account: other)

        ServerRowLabel.forget(a, saved: saved, keychain: keychain)

        XCTAssertEqual(saved.servers.map(\.server), [kept])
        XCTAssertNil(keychain.secret(account: password))
        XCTAssertNil(keychain.secret(account: passphrase))
        XCTAssertEqual(keychain.secret(account: other), "other")
    }
}
#endif
