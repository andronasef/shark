import XCTest
@testable import Shark

final class GroupingTests: XCTestCase {
    private func item(_ name: String, daysAgo: Int, dir: Bool = false, now: Date) -> FileItem {
        FileItem(url: URL(fileURLWithPath: "/g/\(name)"), name: name, isDirectory: dir,
                 dateModified: Calendar.current.date(byAdding: .day, value: -daysAgo, to: now)!)
    }

    func testDateGroupsAreNewestFirstAndKeepInnerOrder() {
        let now = Date()
        let items = [item("a", daysAgo: 40, now: now), item("b", daysAgo: 0, now: now), item("c", daysAgo: 0, now: now), item("d", daysAgo: 3, now: now)]
        let groups = Grouping.group(items, by: .dateModified, now: now)
        XCTAssertEqual(groups.map(\.title), ["Today", "Previous 7 Days", "Earlier"])
        XCTAssertEqual(groups[0].items.map(\.name), ["b", "c"])
    }

    func testKindGroupsKeepPackagesOutOfFolder() {
        let folder = FileItem(url: URL(fileURLWithPath: "/g/dir"), name: "dir", isDirectory: true)
        let app = FileItem(url: URL(fileURLWithPath: "/g/Thing.app"), name: "Thing.app", isDirectory: true, isPackage: true, kindDescription: "Application")
        let groups = Grouping.group([folder, app], by: .kind)
        XCTAssertEqual(groups.map(\.title), ["Application", "Folder"])
    }

    func testNoneProducesNoGroups() {
        XCTAssertTrue(Grouping.group([item("a", daysAgo: 0, now: Date())], by: .none).isEmpty)
    }
}
