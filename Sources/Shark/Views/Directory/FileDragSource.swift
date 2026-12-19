import AppKit
import UniformTypeIdentifiers
import SwiftUI

/// Native multi-item dragging writes one file URL per pasteboard item, including for Finder.
/// One shared monitor avoids installing a monitor for every visible grid cell or sidebar row.
@MainActor
private final class FileDragRegistry {
    static let shared = FileDragRegistry()
    private let views = NSHashTable<DragSourceNSView>.weakObjects()
    private weak var candidate: DragSourceNSView?
    private var start = CGPoint.zero
    private var monitor: Any?

    func register(_ view: DragSourceNSView) {
        views.add(view)
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            self?.handle(event) ?? event
        }
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        switch event.type {
        case .leftMouseDown:
            // A drag inside a text editor (an inline rename sits over its cell) selects text, not files.
            if let editor = event.window?.firstResponder as? NSTextView,
               editor.bounds.contains(editor.convert(event.locationInWindow, from: nil)) {
                candidate = nil
                return event
            }
            candidate = views.allObjects.first { view in
                guard view.window === event.window, !view.isHiddenOrHasHiddenAncestor else { return false }
                // SwiftUI hosts report a bogus, far larger visibleRect, so test the real bounds and
                // then the enclosing scroll view's visible area (cells can sit partly scrolled away).
                let point = view.convert(event.locationInWindow, from: nil)
                guard view.bounds.contains(point) else { return false }
                guard let scroll = view.enclosingScrollView else { return true }
                return scroll.documentVisibleRect.contains(view.convert(point, to: scroll.documentView))
            }
            start = event.locationInWindow
        case .leftMouseUp: candidate = nil
        case .leftMouseDragged:
            guard let source = candidate,
                  hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 5 else { return event }
            candidate = nil
            source.startDrag(event, from: start)
            return nil
        default: break
        }
        return event
    }
}

/// Sits behind a row or cell without taking clicks; the registry starts its drag.
@MainActor
private class DragSourceNSView: NSView, NSDraggingSource {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { FileDragRegistry.shared.register(self) }
    }
    /// `origin` is the mouse-down point in window coordinates, where a cancelled drag slides back to.
    func startDrag(_ event: NSEvent, from origin: CGPoint) {}
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { [] }
}

@MainActor
private final class FileDragNSView: DragSourceNSView {
    var urls: () -> [URL] = { [] }
    /// Which of the dragged URLs are folders. Only server items need it: a server path says nothing about its kind.
    var directories: ([URL]) -> Set<URL> = { _ in [] }
    /// Set while a drag carries server items, which must never be deletable by a drop outside the app.
    private var carriesServerItems = false

    override func startDrag(_ event: NSEvent, from origin: CGPoint) {
        let payload = urls()
        guard !payload.isEmpty else { return }
        let point = convert(origin, from: nil)
        let fallback = NSImage(systemSymbolName: "doc", accessibilityDescription: nil)
        let folders = payload.contains { !$0.isFileURL } ? directories(payload) : []
        carriesServerItems = false
        let items = payload.enumerated().map { index, url in
            var writer: NSPasteboardWriting = url as NSURL
            var icon = index < 6 ? NSWorkspace.shared.icon(forFile: url.path) : fallback
#if Sparkle
            if let location = SFTPLocation(url: url) {
                // A server item drags as a file promise plus Shark's own type; never as an NSURL, and its
                // icon comes from the type, since a server path is not a file here.
                let isFolder = folders.contains(url)
                writer = RemoteFilePromiseProvider(location: location, isDirectory: isFolder)
                carriesServerItems = true
                let type: UTType = isFolder ? .folder : UTType(filenameExtension: (location.path as NSString).pathExtension) ?? .data
                icon = index < 6 ? NSWorkspace.shared.icon(for: type) : fallback
            }
#endif
            let item = NSDraggingItem(pasteboardWriter: writer)
            // Only the front of a pile needs custom artwork; every URL remains in the payload.
            item.setDraggingFrame(CGRect(x: point.x - 16 + CGFloat(min(index, 5) * 3), y: point.y - 16, width: 32, height: 32), contents: icon)
            return item
        }
        let session = beginDraggingSession(with: items, event: event, source: self)
        session.draggingFormation = .pile
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    /// Outside the app a drop can only take a copy, so no other app can make the server forget an item (T-23-29).
    override func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        carriesServerItems && context == .outsideApplication ? [.copy] : [.copy, .move]
    }
}

/// Drags whatever pasteboard writers `items` returns, as a copy (archive entries out of an archive window).
@MainActor
private final class PasteboardDragNSView: DragSourceNSView {
    var items: () -> [NSPasteboardWriting] = { [] }

    override func startDrag(_ event: NSEvent, from origin: CGPoint) {
        let writers = items()
        guard !writers.isEmpty else { return }
        let point = convert(origin, from: nil)
        let draggingItems = writers.enumerated().map { index, writer in
            let item = NSDraggingItem(pasteboardWriter: writer)
            let type = (writer as? NSFilePromiseProvider).flatMap { UTType($0.fileType) } ?? .data
            item.setDraggingFrame(CGRect(x: point.x - 16 + CGFloat(min(index, 5) * 3), y: point.y - 16, width: 32, height: 32),
                                  contents: NSWorkspace.shared.icon(for: type))
            return item
        }
        let session = beginDraggingSession(with: draggingItems, event: event, source: self)
        session.draggingFormation = .pile
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    override func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { [.copy] }
}

private struct PasteboardDragSource: NSViewRepresentable {
    let items: () -> [NSPasteboardWriting]
    func makeNSView(context: Context) -> PasteboardDragNSView { let view = PasteboardDragNSView(); view.items = items; return view }
    func updateNSView(_ view: PasteboardDragNSView, context: Context) { view.items = items }
}

/// A sidebar favorite drags as a shortcut, never as a file, so reordering can't move the folder.
/// Released outside the sidebar with no taker (like Finder), the shortcut is removed.
@MainActor
private final class FavoriteDragNSView: DragSourceNSView {
    var url = URL(fileURLWithPath: "/")
    var onRemove: () -> Void = {}

    override func startDrag(_ event: NSEvent, from origin: CGPoint) {
        guard let data = try? JSONEncoder().encode(FavoriteShortcutTransfer(url: url)) else { return }
        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setData(data, forType: NSPasteboard.PasteboardType(UTType.sharkFavorite.identifier))
        let item = NSDraggingItem(pasteboardWriter: pasteboardItem)
        let point = convert(origin, from: nil)
        item.setDraggingFrame(CGRect(x: point.x - 10, y: point.y - 10, width: 20, height: 20),
                              contents: NSImage(systemSymbolName: "folder", accessibilityDescription: nil))
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    override func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? [.copy, .move, .generic] : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        let cancelledWithEscape = NSApp.currentEvent?.type == .keyDown
        // Only sidebar targets use a favorite shortcut; elsewhere SwiftUI may still report a
        // generic operation for the declared type, so the release point decides.
        guard !cancelledWithEscape, let sidebar = enclosingScrollView, let window = sidebar.window else { return }
        let sidebarFrame = window.convertToScreen(sidebar.convert(sidebar.bounds, to: nil))
        guard !sidebarFrame.contains(screenPoint) else { return }
        session.animatesToStartingPositionsOnCancelOrFail = false
        NSAnimationEffect.disappearingItemDefault.show(centeredAt: screenPoint, size: .zero)
        onRemove()
    }
}

private struct FavoriteDragSource: NSViewRepresentable {
    let url: URL
    let onRemove: () -> Void
    func makeNSView(context: Context) -> FavoriteDragNSView { let view = FavoriteDragNSView(); update(view); return view }
    func updateNSView(_ view: FavoriteDragNSView, context: Context) { update(view) }
    private func update(_ view: FavoriteDragNSView) { view.url = url; view.onRemove = onRemove }
}

private struct FileDragSource: NSViewRepresentable {
    let urls: () -> [URL]
    let directories: ([URL]) -> Set<URL>
    func makeNSView(context: Context) -> FileDragNSView {
        let view = FileDragNSView()
        update(view)
        return view
    }
    func updateNSView(_ view: FileDragNSView, context: Context) { update(view) }
    private func update(_ view: FileDragNSView) { view.urls = urls; view.directories = directories }
}

extension View {
    func pasteboardDragSource(_ items: @escaping () -> [NSPasteboardWriting]) -> some View {
        background(PasteboardDragSource(items: items))
    }

    func favoriteDragSource(url: URL, onRemove: @escaping () -> Void) -> some View {
        background(FavoriteDragSource(url: url, onRemove: onRemove))
    }

    func fileDragSource(item: FileItem, navigationState: NavigationState, orderedItems: [FileItem]? = nil) -> some View {
        background(FileDragSource(urls: {
            let urls = FileDragSelection.urls(dragged: item.url, selected: navigationState.selectedItemIDs,
                                             ordered: (orderedItems ?? navigationState.filteredAndSortedItems).map(\.url))
            if !navigationState.selectedItemIDs.contains(item.url) { navigationState.selectedItemIDs = [item.url] }
            return urls
        }, directories: { urls in
            let wanted = Set(urls)
            return Set((orderedItems ?? navigationState.items).filter { wanted.contains($0.url) && $0.isDirectory }.map(\.url))
        }))
    }
}
