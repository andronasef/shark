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

    func testRememberingTwiceKeepsOneEntryAtTheFrontWithTheNewerPath() {
        let store = SavedServers(defaults: defaults)
        store.remember(alice, path: "/old")
        store.remember(bob, path: "")
        store.remember(alice, path: "/var/www")
        XCTAssertEqual(store.servers.map(\.server), [alice, bob])
        XCTAssertEqual(store.servers.first?.path, "/var/www")
    }

    func testRemoveDeletesAndNothingEvictsEntries() {
        let store = SavedServers(defaults: defaults)
        for index in 0..<25 { store.remember(SFTPServer(user: nil, host: "h\(index)", port: nil), path: "") }
        XCTAssertEqual(store.servers.count, 25)
        store.remove(SFTPServer(user: nil, host: "h3", port: nil))
        XCTAssertEqual(store.servers.count, 24)
        XCTAssertFalse(store.servers.contains { $0.server.host == "h3" })
    }

    func testAnotherInstanceReadsTheSameList() {
        SavedServers(defaults: defaults).remember(alice, path: "/srv")
        XCTAssertEqual(SavedServers(defaults: defaults).servers, [SavedServer(server: alice, path: "/srv")])
    }

    func testStoredDataHoldsNoPassword() throws {
        SavedServers(defaults: defaults).remember(alice, path: "/srv")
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
