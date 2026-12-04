import XCTest
@testable import Shark

final class RecentItemsTests: XCTestCase {
    func testRecordKeepsNewestFirstOnceAndCaps() {
        let defaults = UserDefaults(suiteName: "RecentItemsTests")!
        defaults.removePersistentDomain(forName: "RecentItemsTests")
        let base = Date(timeIntervalSince1970: 1_000)
        for i in 0..<(RecentItems.limit + 5) {
            RecentItems.record(URL(fileURLWithPath: "/f\(i)"), at: base.addingTimeInterval(Double(i)), defaults: defaults)
        }
        RecentItems.record(URL(fileURLWithPath: "/f10"), at: base.addingTimeInterval(500), defaults: defaults)
        let history = RecentItems.history(defaults)
        XCTAssertEqual(history.count, RecentItems.limit)
        XCTAssertEqual(history.first?.path, "/f10")
        XCTAssertEqual(history.filter { $0.path == "/f10" }.count, 1)
        XCTAssertEqual(history[1].path, "/f\(RecentItems.limit + 4)")
    }

    func testServerFilesAreNotRecorded() {
        let defaults = UserDefaults(suiteName: "RecentItemsTests.remote")!
        defaults.removePersistentDomain(forName: "RecentItemsTests.remote")
        RecentItems.record(URL(string: "sftp://me@host/a/b.txt")!, defaults: defaults)
        XCTAssertTrue(RecentItems.history(defaults).isEmpty)
        RecentItems.record(URL(fileURLWithPath: "/a/b.txt"), defaults: defaults)
        XCTAssertEqual(RecentItems.history(defaults).map(\.path), ["/a/b.txt"])
    }

    func testMergeDedupesByNewestDateAndLimits() {
        let d = { (s: Double) in Date(timeIntervalSince1970: s) }
        let shark = [RecentItems.Entry(path: "/a", used: d(30)), RecentItems.Entry(path: "/b", used: d(10))]
        let system = [RecentItems.Entry(path: "/b", used: d(40)), RecentItems.Entry(path: "/c", used: d(20))]
        XCTAssertEqual(RecentItems.merge(shark, system), ["/b", "/a", "/c"])
        XCTAssertEqual(RecentItems.merge(shark, system, limit: 2), ["/b", "/a"])
    }
}
