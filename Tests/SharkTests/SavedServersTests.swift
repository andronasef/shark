#if Sparkle
import XCTest
@testable import Shark

@MainActor
final class SavedServersTests: XCTestCase {
    private var suite = ""
    private var defaults: UserDefaults!

    override func setUp() {
        suite = "SavedServersTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    private let alice = SFTPServer(user: "alice", host: "example.com", port: 2222)
    private let bob = SFTPServer(user: nil, host: "web1", port: nil)

    func testTwoFoldersOfOneServerAreTwoEntriesNewestFirst() {
        let store = SavedServers(defaults: defaults)
        store.remember(alice, path: "/old")
        store.remember(bob, path: "")
        store.remember(alice, path: "/var/www")
        XCTAssertEqual(store.servers.map(\.server), [alice, bob, alice])
        XCTAssertEqual(store.servers.map(\.path), ["/var/www", "", "/old"])
    }

    func testTheSameFolderAgainKeepsOneEntryAtTheTop() {
        let store = SavedServers(defaults: defaults)
        store.remember(alice, path: "/var/www")
        store.remember(bob, path: "")
        store.remember(SFTPServer(user: "alice", host: "example.com", port: 2222), path: "/var/www/")
        XCTAssertEqual(store.servers.map(\.server), [alice, bob])
        XCTAssertEqual(store.servers.first?.path, "/var/www")

        // Port 22 and no port are one server.
        let plain = SFTPServer(user: "u", host: "h", port: nil)
        store.remember(plain, path: "/a")
        store.remember(SFTPServer(user: "u", host: "h", port: 22), path: "/a")
        XCTAssertEqual(store.servers.filter { $0.server == plain }.count, 1)
    }

    func testVersion110DataLoadsUnchangedAndAnotherFolderIsAddedBeside() throws {
        let json = """
        [{"server":{"user":"alice","host":"example.com","port":2222},"path":"/srv"},
         {"server":{"host":"web1"},"path":""}]
        """
        defaults.set(Data(json.utf8), forKey: SavedServers.key)
        let store = SavedServers(defaults: defaults)
        XCTAssertEqual(store.servers, [SavedServer(server: alice, path: "/srv"), SavedServer(server: bob, path: "")])
        store.remember(alice, path: "/var/www")
        XCTAssertEqual(store.servers.map(\.path), ["/var/www", "/srv", ""])
    }

    func testRemoveDeletesAndNothingEvictsEntries() {
        let store = SavedServers(defaults: defaults)
        for index in 0..<25 { store.remember(SFTPServer(user: nil, host: "h\(index)", port: nil), path: "") }
        XCTAssertEqual(store.servers.count, 25)
        store.remove(SavedServer(server: SFTPServer(user: nil, host: "h3", port: nil), path: ""))
        XCTAssertEqual(store.servers.count, 24)
        XCTAssertFalse(store.servers.contains { $0.server.host == "h3" })
    }

    func testRemoveDeletesOnlyThatFolder() {
        let store = SavedServers(defaults: defaults)
        store.remember(alice, path: "/a")
        store.remember(alice, path: "/b")
        store.remove(SavedServer(server: alice, path: "/a/"))
        XCTAssertEqual(store.servers.map(\.path), ["/b"])
    }

    func testAnotherInstanceReadsTheSameList() {
        SavedServers(defaults: defaults).remember(alice, path: "/srv")
        XCTAssertEqual(SavedServers(defaults: defaults).servers, [SavedServer(server: alice, path: "/srv")])
    }

    func testStoredDataHoldsNoPassword() throws {
        let store = SavedServers(defaults: defaults)
        store.remember(alice, path: "/srv")
        store.remember(alice, path: "/var/www")
        let data = try XCTUnwrap(defaults.data(forKey: SavedServers.key))
        let json = String(decoding: data, as: UTF8.self).lowercased()
        XCTAssertFalse(json.contains("password"))
        XCTAssertFalse(json.contains("secret"))
    }

    func testAddressRoundTripsThroughTheParser() throws {
        let entry = SavedServer(server: alice, path: "/my folder")
        guard case .success(let parsed) = SFTPAddress.parse(entry.address) else { return XCTFail("did not parse \(entry.address)") }
        XCTAssertEqual(parsed.server, alice)
        XCTAssertEqual(parsed.path, "/my folder")
    }
}
#endif
