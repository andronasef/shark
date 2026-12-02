import Foundation
import Testing
@testable import Shark

@MainActor
struct SidebarHoverTrackerTests {
    @Test func pointerLightsTheRowItIsOverAndNothingOutside() {
        let tracker = SidebarHoverTracker()
        let header = UUID(), row = UUID(), section = UUID()
        tracker.setFrame(CGRect(x: 0, y: 0, width: 200, height: 26), for: header)
        tracker.setFrame(CGRect(x: 0, y: 26, width: 200, height: 32), for: row)
        tracker.setFrame(CGRect(x: 0, y: 0, width: 200, height: 300), for: section)

        tracker.setLocation(CGPoint(x: 50, y: 10))
        #expect(tracker.hovered == header)
        tracker.setLocation(CGPoint(x: 50, y: 40))
        #expect(tracker.hovered == row)
        tracker.setLocation(CGPoint(x: 50, y: 200))
        #expect(tracker.hovered == section)
        tracker.setLocation(nil)
        #expect(tracker.hovered == nil)
    }

    @Test func scrollingMovesTheHoverWithTheRows() {
        let tracker = SidebarHoverTracker()
        let first = UUID(), second = UUID()
        tracker.setFrame(CGRect(x: 0, y: 0, width: 200, height: 32), for: first)
        tracker.setFrame(CGRect(x: 0, y: 32, width: 200, height: 32), for: second)
        tracker.setLocation(CGPoint(x: 50, y: 40))
        #expect(tracker.hovered == second)

        // Scrolled 32 pt: the rows moved out from under the pointer, so nothing is hovered.
        tracker.setFrame(CGRect(x: 0, y: -32, width: 200, height: 32), for: first)
        tracker.setFrame(CGRect(x: 0, y: 0, width: 200, height: 32), for: second)
        #expect(tracker.hovered == nil)
        tracker.setFrame(nil, for: second)
        tracker.setLocation(CGPoint(x: 50, y: 10))
        #expect(tracker.hovered == nil)
    }

    @Test func framesThatMoveWithNoPointerAreStillMatchedLater() {
        let tracker = SidebarHoverTracker()
        let row = UUID()
        // The sidebar animating in: frames change while the pointer is elsewhere.
        for x in stride(from: -200, through: 0, by: 20) {
            tracker.setFrame(CGRect(x: CGFloat(x), y: 0, width: 200, height: 32), for: row)
        }
        #expect(tracker.hovered == nil)
        tracker.setLocation(CGPoint(x: 50, y: 10))
        #expect(tracker.hovered == row)
    }
}
