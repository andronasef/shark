import SwiftUI
import AppKit

/// Double-clicking the empty space below a details table's rows runs `action` (go up one level), and
/// double-clicking anywhere on a row, in any column, runs `onRow`. SwiftUI's `Table` exposes no background
/// gesture and a tap gesture covers only a cell's own content, so this finds the underlying NSTableView.
struct TableMarginDoubleClickModifier: ViewModifier {
    let action: () -> Void
    /// Returns false to let the click through (a group header, the folder arrow, a rename in progress).
    let onRow: (Int) -> Bool

    func body(content: Content) -> some View {
        content.overlay(TableMarginRegion(action: action, onRow: onRow))
    }
}

private struct TableMarginRegion: NSViewRepresentable {
    let action: () -> Void
    let onRow: (Int) -> Bool

    func makeNSView(context: Context) -> TableMarginNSView {
        let view = TableMarginNSView()
        view.action = action
        view.onRow = onRow
        return view
    }

    func updateNSView(_ view: TableMarginNSView, context: Context) {
        view.action = action
        view.onRow = onRow
    }

    static func dismantleNSView(_ view: TableMarginNSView, coordinator: ()) {
        view.stopMonitoring()
    }
}

private final class TableMarginNSView: NSView {
    var action: (() -> Void)?
    var onRow: ((Int) -> Bool)?
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopMonitoring()
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self, event.clickCount == 2,
                  event.window === self.window,
                  !self.isHiddenOrHasHiddenAncestor,
                  self.bounds.intersection(self.visibleRect).contains(self.convert(event.locationInWindow, from: nil)),
                  let hit = self.window?.contentView?.hitTest(event.locationInWindow),
                  let table = hit.enclosingTableView else { return event }
            let row = table.row(at: table.convert(event.locationInWindow, from: nil))
            if row >= 0 { return self.onRow?(row) == true ? nil : event }
            guard MouseSetting.marginDoubleClickUp.isEnabled else { return event }
            self.action?()
            return nil
        }
    }

    func stopMonitoring() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private extension NSView {
    var enclosingTableView: NSTableView? {
        var view: NSView? = self
        while let current = view {
            if let table = current as? NSTableView { return table }
            view = current.superview
        }
        return nil
    }
}

extension View {
    func onTableDoubleClick(margin action: @escaping () -> Void, row: @escaping (Int) -> Bool) -> some View {
        modifier(TableMarginDoubleClickModifier(action: action, onRow: row))
    }
}
