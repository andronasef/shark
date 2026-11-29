import XCTest
@testable import Shark

final class ServerAddressTests: XCTestCase {
    func testParseAcceptsSupportedSchemesOnly() throws {
        XCTAssertNoThrow(try ServerAddress.parse("smb://nas/share").get())
        XCTAssertNoThrow(try ServerAddress.parse(" AFP://nas.local ").get())
        XCTAssertNoThrow(try ServerAddress.parse("nfs://10.0.0.2/export").get())
        XCTAssertEqual(ServerAddress.parse("").mapError { $0 }, .failure(.empty))
        XCTAssertEqual(ServerAddress.parse("https://example.com").mapError { $0 }, .failure(.unsupportedScheme))
        XCTAssertEqual(ServerAddress.parse("nas/share").mapError { $0 }, .failure(.unsupportedScheme))
        XCTAssertEqual(ServerAddress.parse("smb://").mapError { $0 }, .failure(.missingHost))
    }

    func testRecentsDropCredentialsDedupeAndCap() throws {
        let defaults = UserDefaults(suiteName: "server-\(UUID().uuidString)")!
        RecentServers.remember(URL(string: "smb://andrew:secret@nas/share")!, in: defaults)
        XCTAssertEqual(defaults.stringArray(forKey: RecentServers.key), ["smb://nas/share"])
        RecentServers.remember(URL(string: "smb://nas/share")!, in: defaults)
        XCTAssertEqual(defaults.stringArray(forKey: RecentServers.key)?.count, 1)
        for i in 0..<15 { RecentServers.remember(URL(string: "smb://h\(i)/s")!, in: defaults) }
        XCTAssertEqual(defaults.stringArray(forKey: RecentServers.key)?.count, RecentServers.limit)
        XCTAssertEqual(defaults.stringArray(forKey: RecentServers.key)?.first, "smb://h14/s")
    }

    func testPlaceSettingMapsDefaultFavorites() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        XCTAssertEqual(PlaceSetting.forFavorite(URL(fileURLWithPath: "/Applications")), .applications)
        XCTAssertEqual(PlaceSetting.forFavorite(home.appendingPathComponent("Downloads")), .downloads)
        XCTAssertNil(PlaceSetting.forFavorite(home.appendingPathComponent("Projects")))
    }
}
