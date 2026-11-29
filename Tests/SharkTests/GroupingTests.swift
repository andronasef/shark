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

    func testItemWithoutAKindGetsANamedGroup() {
        let plain = FileItem(url: URL(fileURLWithPath: "/g/x"), name: "x", isDirectory: false)
        XCTAssertEqual(Grouping.group([plain], by: .kind).map(\.title), ["Other"])
    }

    func testNoneProducesNoGroups() {
        XCTAssertTrue(Grouping.group([item("a", daysAgo: 0, now: Date())], by: .none).isEmpty)
    }

    // MARK: Up and Down in a grouped icon grid (4 columns: group A has 5 items, B has 3)

    private func move(_ index: Int, down: Bool, groups: [Int] = [5, 3], count: Int = 8) -> Int {
        GridNavigation.verticalTarget(from: index, down: down, columns: 4, itemCount: count, groups: groups)
    }

    func testDownStaysInTheColumnAndClampsToTheLastRowOfAGroup() {
        XCTAssertEqual(move(0, down: true), 4)   // 5-item group: row 2 holds only item 4, so every column clamps to it
        XCTAssertEqual(move(3, down: true), 4)
    }

    func testDownFromAGroupsLastRowEntersTheNextGroupsFirstRow() {
        XCTAssertEqual(move(4, down: true), 5)
        XCTAssertEqual(move(1, down: true, groups: [4, 3], count: 7), 5)   // full last row: column 1 -> next group's column 1
        XCTAssertEqual(move(3, down: true, groups: [4, 2], count: 6), 5)   // next group has no column 3: its last item
    }

    func testUpFromAGroupsFirstRowEntersThePreviousGroupsLastRow() {
        XCTAssertEqual(move(5, down: false), 4)
        XCTAssertEqual(move(7, down: false), 4)   // column 2 does not exist in the 1-item last row
        XCTAssertEqual(move(4, down: false), 0)
        XCTAssertEqual(move(0, down: false), 0)
    }

    func testLastRowOfTheLastGroupGoesToTheLastItem() {
        XCTAssertEqual(move(6, down: true), 7)
        XCTAssertEqual(move(7, down: true), 7)
    }

    func testFlatGridMatchesPlainColumnArithmetic() {
        XCTAssertEqual(move(9, down: true, groups: [], count: 12), 11)
        XCTAssertEqual(move(5, down: true, groups: [], count: 12), 9)
        XCTAssertEqual(move(5, down: false, groups: [], count: 12), 1)
        XCTAssertEqual(move(2, down: false, groups: [], count: 12), 2)
    }

    @MainActor
    func testArrowKeysInAGroupedGridUseGroupRows() {
        let state = NavigationState()
        // Kinds: five "Text" files then three "Image" files; groups sort alphabetically: Image (3), Text (5).
        state.items = (0..<5).map { FileItem(url: URL(fileURLWithPath: "/g/t\($0).txt"), name: "t\($0).txt", isDirectory: false, kindDescription: "Text") }
            + (0..<3).map { FileItem(url: URL(fileURLWithPath: "/g/i\($0).png"), name: "i\($0).png", isDirectory: false, kindDescription: "Image") }
        state.viewMode = .grid
        state.gridColumnCount = 4
        state.groupField = .kind
        XCTAssertEqual(state.itemGroups.map(\.title), ["Image", "Text"])
        let order = state.filteredAndSortedItems
        state.click(order[0], command: false, shift: false)   // first image
        state.selectBelowItem()
        XCTAssertEqual(state.selectedItemIDs, [order[3].id], "Down from the only row of a group lands on the next group's first row, same column")
        state.selectBelowItem()
        XCTAssertEqual(state.selectedItemIDs, [order[7].id], "second row of the 5-item group holds one item")
        state.selectAboveItem()
        XCTAssertEqual(state.selectedItemIDs, [order[3].id])
        state.selectAboveItem()
        XCTAssertEqual(state.selectedItemIDs, [order[0].id])
    }

    @MainActor
    func testGroupingAppliesOnlyToIconsAndList() {
        let state = NavigationState()
        state.items = [FileItem(url: URL(fileURLWithPath: "/g/a.txt"), name: "a.txt", isDirectory: false, kindDescription: "Text"),
                       FileItem(url: URL(fileURLWithPath: "/g/b.png"), name: "b.png", isDirectory: false, kindDescription: "Image")]
        state.groupField = .kind
        state.viewMode = .details
        XCTAssertEqual(state.itemGroups.count, 2)
        state.viewMode = .compact
        XCTAssertTrue(state.itemGroups.isEmpty, "Columns draw no headers, so items keep plain sort order")
        state.viewMode = .grid
        XCTAssertEqual(state.itemGroups.count, 2)
    }
}
