import AppKit

/// Tells a second click on the same item inside the system double-click interval, for views whose
/// rows and cells use `onTapGesture` and so get no click count.
/// A class, so recording a click doesn't write view state and redraw the grid.
final class DoubleClickTracker {
    private var lastURL: URL?
    private var lastTime: TimeInterval = 0

    /// Records the click; true when it completes a double click, which then resets the tracker.
    func isDoubleClick(
        on url: URL,
        at now: TimeInterval = ProcessInfo.processInfo.systemUptime,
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
