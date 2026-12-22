import AppKit
import SwiftUI

/// Alternating row stripes in the theme's colors behind the List table, whose own stripes are off while a theme
/// is set. Sits behind the table and draws only what is on screen, following its scrolling.
struct ThemedTableStripes: NSViewRepresentable {
    let color: NSColor

    func makeNSView(context: Context) -> TableStripesNSView { TableStripesNSView() }

    func updateNSView(_ view: TableStripesNSView, context: Context) {
        view.color = color
        // The table may not exist yet, or its rows may have just changed.
        DispatchQueue.main.async { [weak view] in view?.attach() }
    }
}

final class TableStripesNSView: NSView {
    var color: NSColor = .clear { didSet { needsDisplay = true } }
    private weak var table: NSTableView?
    private var observers: [NSObjectProtocol] = []

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { detach() } else { DispatchQueue.main.async { [weak self] in self?.attach() } }
    }

    func attach() {
        needsDisplay = true
        guard window != nil, let found = adjacentTableView(), found !== table, let clip = found.enclosingScrollView?.contentView else { return }
        detach()
        table = found
        clip.postsBoundsChangedNotifications = true
        found.postsFrameChangedNotifications = true
        for (name, object) in [(NSView.boundsDidChangeNotification, clip as NSView), (NSView.frameDidChangeNotification, found)] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.needsDisplay = true }
            })
        }
    }

    private func detach() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        table = nil
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let table, table.window === window, let clip = table.enclosingScrollView?.contentView else { return }
        let visible = table.visibleRect
        guard visible.height > 0 else { return }
        color.setFill()
        // The rows can start above the visible part, under the column header.
        NSBezierPath(rect: convert(clip.bounds, from: clip)).addClip()
        for rect in Self.stripes(rows: table.rows(in: visible), count: table.numberOfRows, rect: table.rect(ofRow:),
                                 rowHeight: table.rowHeight + table.intercellSpacing.height, until: clip.bounds.maxY) {
            var stripe = convert(rect, from: table)
            stripe.origin.x = 0
            stripe.size.width = bounds.width
            stripe.fill(using: .sourceOver)
        }
    }

    /// Every second row that is showing, then the empty space below the last row at the same rhythm, as in Finder.
    static func stripes(rows: NSRange, count: Int, rect: (Int) -> NSRect, rowHeight: CGFloat, until bottom: CGFloat) -> [NSRect] {
        var result = (rows.location..<(rows.location + rows.length)).filter { $0 % 2 == 1 }.map(rect)
        guard rows.location + rows.length >= count, rowHeight > 0 else { return result }
        let height = count > 0 ? rect(count - 1).height : rowHeight
        var y = count > 0 ? rect(count - 1).maxY : 0
        var row = count
        while y < bottom {
            if row % 2 == 1 { result.append(NSRect(x: 0, y: y, width: 1, height: height)) }
            y += height
            row += 1
        }
        return result
    }
}
