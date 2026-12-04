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

    /// Downloads each server file into a fresh preview folder and returns local URLs in input order;
    /// Mac URLs pass through as they are.
    @MainActor
    func prepareRemote(_ urls: [URL]) async throws -> [URL] {
        var result: [URL] = []
        for url in urls {
            guard let location = SFTPLocation(url: url) else { result.append(url); continue }
            let name = (location.path as NSString).lastPathComponent
            let copy = try RemoteEditCache.shared.previewFolder().appendingPathComponent(name)
            let title = L10n.format("Preparing preview of “%@”", L10n.literal(name))
            try await SFTPTransfers.shared.fulfilPromise(location, isDirectory: false, to: copy, title: title)
            result.append(copy)
        }
        return result
    }

    @MainActor
    private func toggleRemote(_ urls: [URL], panel: QLPreviewPanel) {
        if panel.isVisible && remoteKey == urls {
            panel.orderOut(nil)
            return
        }
        preparing = Task { @MainActor in
            defer { preparing = nil }
            guard let local = try? await prepareRemote(urls), !local.isEmpty, !Task.isCancelled else { return }
            remoteKey = urls
            show(local, in: panel)
        }
    }
    #endif

    @MainActor
    public func toggleQuickLook(for urls: [URL]) {
        guard let panel = QLPreviewPanel.shared() else { return }

        #if Sparkle
        if urls.contains(where: { !$0.isFileURL }) { return toggleRemote(urls, panel: panel) }
        remoteKey = nil
        #endif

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
