import AppKit

/// Tells a second click on the same item inside the system double-click interval, for views whose
/// rows and cells use `onTapGesture` and so get no click count.
/// A class, so recording a click doesn't write view state and redraw the grid.
final class DoubleClickTracker {
    /// When the click happened, not when it is handled: a busy moment after the first click (selecting,
    /// previewing) delays the second one's handling past the interval, and the double click was lost.
    static var eventTime: TimeInterval {
        let now = ProcessInfo.processInfo.systemUptime
        guard let event = NSApp?.currentEvent, [.leftMouseUp, .leftMouseDown].contains(event.type) else { return now }
        return min(event.timestamp, now)
    }

    private var lastURL: URL?
    private var lastTime: TimeInterval = 0

    /// Records the click; true when it completes a double click, which then resets the tracker.
    func isDoubleClick(
        on url: URL,
        at now: TimeInterval = DoubleClickTracker.eventTime,
        interval: TimeInterval = NSEvent.doubleClickInterval
    ) -> Bool {
        if lastURL == url && now - lastTime < interval {
            lastURL = nil
            lastTime = 0
            return true
        }
        lastURL = url
        lastTime = now
        return false
    }
}
