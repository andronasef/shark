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
}
#endif
