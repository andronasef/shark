import Foundation
import Testing
@testable import Shark

@MainActor
struct SelectionFlagTests {
    private func state() -> (NavigationState, [FileItem]) {
        let items = (0..<3).map { FileItem(url: URL(fileURLWithPath: "/tmp/f\($0)"), name: "f\($0)", isDirectory: false) }
        let nav = NavigationState(initialURL: URL(fileURLWithPath: "/tmp"), readDirectory: { _, _ in items })
        nav.items = items
        return (nav, items)
    }

    @Test func flagsFollowTheSelection() {
        let (nav, items) = state()
        let flags = items.map { nav.selectionFlag(for: $0.id) }
        #expect(!nav.hasSelection)
        nav.selectedItemIDs = [items[0].id]
        #expect(flags.map(\.isSelected) == [true, false, false])
        #expect(nav.hasSelection)
        nav.selectedItemIDs = [items[1].id, items[2].id]
        #expect(flags.map(\.isSelected) == [false, true, true])
        nav.selectedItemIDs = []
        #expect(flags.map(\.isSelected) == [false, false, false])
        #expect(!nav.hasSelection)
    }

    @Test func aNewFlagStartsWithTheCurrentState() {
        let (nav, items) = state()
        nav.selectedItemIDs = [items[1].id]
        #expect(nav.selectionFlag(for: items[1].id).isSelected)
        #expect(!nav.selectionFlag(for: items[0].id).isSelected)
    }
}
