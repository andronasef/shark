import Foundation
import Testing
@testable import Shark

struct IconGridGeometryTests {
    private func hits(
        _ rect: CGRect, itemCount: Int = 20, columns: Int = 6, iconSize: CGFloat = 64, width: CGFloat = 800
    ) -> [Int] {
        IconGridGeometry.indices(
            intersecting: rect, itemCount: itemCount, columns: columns, iconSize: iconSize, containerWidth: width)
    }

    @Test func gapsSelectNothing() {
        #expect(hits(CGRect(x: 130, y: 40, width: 20, height: 60)).isEmpty)
        #expect(hits(CGRect(x: 30, y: 124, width: 60, height: 20)).isEmpty)
    }

    @Test func selectsOnlyTouchedCells() {
        #expect(hits(CGRect(x: 40, y: 40, width: 30, height: 30)) == [0])
        #expect(hits(CGRect(x: 100, y: 40, width: 70, height: 60)) == [0, 1])
        #expect(hits(CGRect(x: 100, y: 100, width: 70, height: 60)) == [0, 1, 6, 7])
    }

    @Test func nothingBeyondTheItems() {
        #expect(hits(CGRect(x: 420, y: 150, width: 20, height: 20), itemCount: 8).isEmpty)
        #expect(hits(CGRect(x: 40, y: 1000, width: 30, height: 30)).isEmpty)
        #expect(hits(CGRect(x: 0, y: 0, width: 10, height: 10)).isEmpty)
        #expect(hits(CGRect(x: 0, y: 150, width: 800, height: 20), itemCount: 8) == [6, 7])
        #expect(hits(CGRect(x: 0, y: 0, width: 800, height: 800), itemCount: 0).isEmpty)
        #expect(hits(CGRect(x: -1e12, y: -1e12, width: 2e12, height: 2e12), itemCount: 8).count == 8)
    }

    @Test func columnWidthIsCapped() {
        #expect(hits(CGRect(x: 143, y: 40, width: 4, height: 40), itemCount: 10, columns: 2, width: 340) == [0])
        #expect(hits(CGRect(x: 297, y: 40, width: 3, height: 40), itemCount: 10, columns: 2, width: 340).isEmpty)
    }

    @Test func largeIcons() {
        #expect(hits(CGRect(x: 177, y: 30, width: 18, height: 30), itemCount: 10, columns: 5, iconSize: 128, width: 900).isEmpty)
        #expect(hits(CGRect(x: 170, y: 30, width: 30, height: 30), itemCount: 10, columns: 5, iconSize: 128, width: 900) == [0, 1])
    }

    // MARK: Grouped grid: every group starts on its own row, under a header

    private let groups = [5, 3]

    @Test func groupsStartBelowTheirHeaderOnANewRow() {
        func frame(_ i: Int) -> CGRect {
            IconGridGeometry.frame(ofIndex: i, columns: 4, iconSize: 64, containerWidth: 800, groups: groups)
        }
        // Header (18) and row spacing (24) sit above the first row; a row is 102 + 24 tall.
        #expect(frame(0).minY == CGFloat(20 + 18 + 24))
        #expect(frame(4).minY == frame(0).minY + CGFloat(126))
        #expect(frame(4).minX == frame(0).minX)
        // Group 2 starts after group 1's two rows and its own header, not at index 5 / 4 = row 1.
        #expect(frame(5).minY == frame(4).minY + CGFloat(126 + 18 + 24))
        #expect(frame(5).minX == frame(0).minX)
        #expect(frame(7).minX == frame(2).minX)
        #expect(frame(5).minY != IconGridGeometry.frame(ofIndex: 5, columns: 4, iconSize: 64, containerWidth: 800).minY)
    }

    @Test func eachCellOfAGroupedGridIsHitOnlyByItsOwnFrame() {
        for i in 0..<8 {
            let frame = IconGridGeometry.frame(ofIndex: i, columns: 4, iconSize: 64, containerWidth: 800, groups: groups)
            let hit = IconGridGeometry.indices(
                intersecting: frame.insetBy(dx: 5, dy: 5), itemCount: 8, columns: 4, iconSize: 64, containerWidth: 800, groups: groups)
            #expect(hit == [i])
        }
    }

    @Test func headersAndGapsSelectNothingAndSpansCrossGroups() {
        let g2 = IconGridGeometry.frame(ofIndex: 5, columns: 4, iconSize: 64, containerWidth: 800, groups: groups)
        let g1Row2 = IconGridGeometry.frame(ofIndex: 4, columns: 4, iconSize: 64, containerWidth: 800, groups: groups)
        let header = CGRect(x: 0, y: g1Row2.maxY + 30, width: 800, height: 10)
        #expect(IconGridGeometry.indices(intersecting: header, itemCount: 8, columns: 4, iconSize: 64, containerWidth: 800, groups: groups).isEmpty)
        let span = CGRect(x: 0, y: g1Row2.minY + 5, width: 800, height: g2.maxY - g1Row2.minY - 10)
        #expect(IconGridGeometry.indices(intersecting: span, itemCount: 8, columns: 4, iconSize: 64, containerWidth: 800, groups: groups) == [4, 5, 6, 7])
    }
}

@MainActor
struct IconGridItemViewTests {
    private func cell(_ item: FileItem, selected: Bool = false) -> IconGridItemView {
        IconGridItemView(
            item: item, iconSize: 64, isSelected: selected, isRenaming: false,
            onSubfolderNavigate: { _, _ in })
    }

    private func file(tags: [FileTag] = [], cloud: CloudState = .notCloud) -> FileItem {
        FileItem(
            url: URL(fileURLWithPath: "/g/a.txt"), name: "a.txt", isDirectory: false,
            dateModified: Date(timeIntervalSince1970: 0), dateCreated: Date(timeIntervalSince1970: 0), cloudState: cloud, tags: tags)
    }

    /// Tags live in an xattr and a finished iCloud download keeps size and mtime, so the cell must
    /// compare them or it keeps drawing the old dots and badge.
    @Test func cellRedrawsWhenOnlyTagsOrCloudStateChange() {
        #expect(cell(file()) == cell(file()))
        #expect(cell(file()) != cell(file(tags: [FileTag(name: "Red", color: 6)])))
        #expect(cell(file(cloud: .cloudOnly)) != cell(file(cloud: .synced)))
        #expect(cell(file()) != cell(file(), selected: true))
    }
}

struct GroupedTableRowTests {
    @Test func rowsAndItemsMapBothWaysAndHeadersAreNotItems() {
        func item(_ name: String) -> FileItem {
            FileItem(url: URL(fileURLWithPath: "/g/" + name), name: name, isDirectory: false,
                     dateModified: .distantPast, dateCreated: .distantPast)
        }
        let groups = [ItemGroup(title: "A", items: [item("1"), item("2")]), ItemGroup(title: "B", items: [item("3")])]
        #expect((0..<3).map { ItemGroup.tableRow(ofItem: $0, groups: groups) } == [1, 2, 4])
        #expect((0..<6).map { ItemGroup.itemIndex(atTableRow: $0, groups: groups) } == [nil, 0, 1, nil, 2, nil])
        #expect(ItemGroup.tableRow(ofItem: 7, groups: []) == 7 && ItemGroup.itemIndex(atTableRow: 7, groups: []) == 7)
    }
}

struct DoubleClickTrackerTests {
    @Test func secondClickOnTheSameItemInsideTheIntervalIsADoubleClick() {
        var clicks = DoubleClickTracker()
        let a = URL(fileURLWithPath: "/a"), b = URL(fileURLWithPath: "/b")
        let first = clicks.isDoubleClick(on: a, at: 10, interval: 0.5)
        let second = clicks.isDoubleClick(on: a, at: 10.3, interval: 0.5)
        // The double click is used up: a third click starts over.
        let third = clicks.isDoubleClick(on: a, at: 10.4, interval: 0.5)
        let otherItem = clicks.isDoubleClick(on: b, at: 10.5, interval: 0.5)
        let tooLate = clicks.isDoubleClick(on: b, at: 11.5, interval: 0.5)
        #expect([first, second, third, otherItem, tooLate] == [false, true, false, false, false])
    }
}
