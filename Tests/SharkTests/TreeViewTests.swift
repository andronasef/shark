import Foundation
import Testing
@testable import Shark

@MainActor
struct TreeViewTests {
    private func item(_ path: String, folder: Bool = false) -> FileItem {
        FileItem(url: URL(fileURLWithPath: path), name: (path as NSString).lastPathComponent, isDirectory: folder)
    }

    @Test func openFoldersShowTheirItemsBelowThemOneLevelDeeper() {
        let a = item("/r/a", folder: true), b = item("/r/b", folder: true), f = item("/r/f")
        let a1 = item("/r/a/1", folder: true), a2 = item("/r/a/2"), a11 = item("/r/a/1/x"), b1 = item("/r/b/y")
        let rows = TreeRows.flatten(
            [a, b, f],
            children: [a.url: [a2, a1], a1.url: [a11], b.url: [b1]],
            expanded: [a.url, a1.url],
            sort: { $0.sorted { $0.name < $1.name } }
        )
        #expect(rows.map(\.item.name) == ["a", "1", "x", "2", "b", "f"])
        #expect(rows.map(\.depth) == [0, 1, 2, 1, 0, 0])
    }

    @Test func togglingAFolderReadsItOnceAndShowsItsItems() async {
        let reads = Counter()
        let nav = NavigationState(initialURL: URL(fileURLWithPath: "/r"), readDirectory: { url, _ in
            await reads.bump()
            return url.path == "/r"
                ? [FileItem(url: URL(fileURLWithPath: "/r/a"), name: "a", isDirectory: true)]
                : [FileItem(url: url.appendingPathComponent("in"), name: "in", isDirectory: false)]
        }, folderViews: nil)
        nav.viewMode = .details
        await nav.reloadCurrentDirectory()
        let folder = nav.filteredAndSortedItems[0]

        await nav.toggleExpanded(folder)
        #expect(nav.filteredAndSortedItems.map(\.name) == ["a", "in"])
        #expect(nav.treeDepths[URL(fileURLWithPath: "/r/a/in")] == 1)

        nav.selectedItemIDs = [URL(fileURLWithPath: "/r/a/in")]
        #expect(nav.selectedItems.map(\.name) == ["in"])

        await nav.toggleExpanded(folder)
        #expect(nav.filteredAndSortedItems.map(\.name) == ["a"])
        #expect(nav.selectedItemIDs.isEmpty)

        await nav.toggleExpanded(folder)
        #expect(await reads.count == 2)
    }

    @Test func rightOpensLeftClosesAndLeftOnAChildGoesToItsFolder() async {
        let nav = NavigationState(initialURL: URL(fileURLWithPath: "/r"), readDirectory: { url, _ in
            url.path == "/r"
                ? [FileItem(url: URL(fileURLWithPath: "/r/a"), name: "a", isDirectory: true)]
                : [FileItem(url: url.appendingPathComponent("in"), name: "in", isDirectory: false)]
        }, folderViews: nil)
        nav.viewMode = .details
        await nav.reloadCurrentDirectory()
        let a = URL(fileURLWithPath: "/r/a")
        nav.selectedItemIDs = [a]

        await nav.treeArrow(right: true)
        #expect(nav.expandedFolders == [a])

        nav.selectedItemIDs = [URL(fileURLWithPath: "/r/a/in")]
        await nav.treeArrow(right: false)
        #expect(nav.selectedItemIDs == [a])

        await nav.treeArrow(right: false)
        #expect(nav.expandedFolders.isEmpty)
    }
}

private actor Counter {
    private(set) var count = 0
    func bump() { count += 1 }
}
