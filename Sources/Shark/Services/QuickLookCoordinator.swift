import AppKit
@preconcurrency import QuickLookUI

public final class QuickLookCoordinator: NSObject, Sendable {
    public static let shared = QuickLookCoordinator()

    @MainActor
    public private(set) var previewURLs: [URL] = []

    private override init() {
        super.init()
    }

    #if Sparkle
    /// The server URLs behind `previewURLs` while they are local copies, so the same selection toggles the panel closed.
    @MainActor private var remoteKey: [URL]?
    @MainActor private var preparing: Task<Void, Never>?
    @MainActor private var escMonitor: Any?

    /// A preview download is under way (its Preparing preview row is showing).
    @MainActor var isPreparing: Bool { preparing != nil }

    /// Downloads each server file that may be previewed into a fresh preview folder and returns local URLs in
    /// input order; Mac URLs pass through. Folders, unreadable files and files over the limit are left out, and
    /// when the limit alone leaves nothing the status bar says so.
    @MainActor
    func prepareRemote(_ urls: [URL]) async throws -> [URL] {
        var listings: [SFTPLocation: [String: FileItem]] = [:]
        var plan: [(url: URL, location: SFTPLocation?)] = []
        var tooLarge = false
        for url in urls {
            guard let location = SFTPLocation(url: url) else { plan.append((url, nil)); continue }
            guard let parent = location.parent else { continue }
            if listings[parent] == nil {
                let listed = try await SFTPService.shared.list(parent.url, showHidden: true)
                listings[parent] = Dictionary(listed.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
            }
            var entry = listings[parent]?[(location.path as NSString).lastPathComponent]
            // A link's own size says nothing about what `get` would fetch: judge its target.
            if entry?.isSymlink == true { entry = await SFTPService.shared.linkTarget(location) }
            switch RemotePreviewDecision.decide(entry) {
            case .download: plan.append((url, location))
            case .tooLarge: tooLarge = true
            case .ignore: break
            }
        }
        try Task.checkCancellation()
        if plan.isEmpty, tooLarge {
            SFTPTransfers.shared.post(notice: L10n.text("Too large to preview (over 50 MB). Open it to view."), seconds: 5)
        }
        var result: [URL] = []
        for (url, location) in plan {
            guard let location else { result.append(url); continue }
            let name = (location.path as NSString).lastPathComponent
            let copy = try RemoteEditCache.shared.previewFolder().appendingPathComponent(name)
            let title = L10n.format("Preparing preview of “%@”", L10n.literal(name))
            try await SFTPTransfers.shared.fulfilPromise(location, isDirectory: false, to: copy, title: title)
            result.append(copy)
        }
        return result
    }

    /// Stops a preview download, which removes its row and partial file. False when none was running.
    @MainActor
    @discardableResult
    func cancelPreparing() -> Bool {
        guard let task = preparing else { return false }
        task.cancel()
        return true
    }

    @MainActor
    private func toggleRemote(_ urls: [URL]) {
        if let panel = QLPreviewPanel.sharedPreviewPanelExists() ? QLPreviewPanel.shared() : nil,
           panel.isVisible, remoteKey == urls {
            panel.orderOut(nil)
            return
        }
        // Esc stops the download instead of reaching whatever has focus.
        escMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event }
            let cancelled = MainActor.assumeIsolated { self?.cancelPreparing() == true }
            return cancelled ? nil : event
        }
        preparing = Task { @MainActor in
            defer {
                preparing = nil
                if let escMonitor { NSEvent.removeMonitor(escMonitor) }
                escMonitor = nil
            }
            guard let local = try? await prepareRemote(urls), !local.isEmpty, !Task.isCancelled,
                  let panel = QLPreviewPanel.shared() else { return }
            remoteKey = urls
            show(local, in: panel)
        }
    }
    #endif

    @MainActor
    public func toggleQuickLook(for urls: [URL]) {
        #if Sparkle
        // Space again while a download runs cancels it.
        if cancelPreparing() { return }
        if urls.contains(where: { !$0.isFileURL }) { return toggleRemote(urls) }
        remoteKey = nil
        #endif
        guard let panel = QLPreviewPanel.shared() else { return }

        if panel.isVisible && previewURLs == urls {
            panel.orderOut(nil)
            return
        }
        show(urls, in: panel)
    }

    @MainActor
    private func show(_ urls: [URL], in panel: QLPreviewPanel) {
        self.previewURLs = urls
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    @MainActor
    public func updateQuickLook(urls: [URL]) {
        self.previewURLs = urls
        if let panel = QLPreviewPanel.shared(), panel.isVisible {
            panel.reloadData()
        }
    }
}

extension QuickLookCoordinator: QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    public func numberOfPreviewItems(in panel: QLPreviewPanel?) -> Int {
        MainActor.assumeIsolated {
            previewURLs.count
        }
    }

    public func previewPanel(_ panel: QLPreviewPanel?, previewItemAt index: Int) -> (any QLPreviewItem)? {
        MainActor.assumeIsolated {
            guard index >= 0 && index < previewURLs.count else { return nil }
            return previewURLs[index] as NSURL
        }
    }
}

#if Sparkle
/// What Quick Look does with one server entry, from its fresh listing.
enum RemotePreviewDecision {
    case download, tooLarge, ignore

    /// Decimal MB, like the sizes ByteCountFormatter shows.
    static let limit: Int64 = 50_000_000

    /// A missing (nil) or unreadable entry and a folder do nothing; a file past the limit is not fetched.
    static func decide(_ entry: FileItem?) -> Self {
        guard let entry, !entry.isDirectory else { return .ignore }
        return entry.fileSize > limit ? .tooLarge : .download
    }
}
#endif
