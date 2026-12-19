import AppKit
import SwiftUI

/// Small window showing a live folder size count with Cancel, then the final size with Done.
/// Closing it (Cancel, Esc, close button) stops its calculations.
@MainActor
final class FolderSizeWindowController: NSWindowController, NSWindowDelegate {
    private static var controllers: [FolderSizeWindowController] = []
    private let urls: [URL]

    static func show(urls: [URL]) {
        let urls = urls.map(\.standardizedFileURL)
        guard !urls.isEmpty else { return }
        for url in urls { FolderSizeCalculator.shared.requestSize(for: url) }
        if let open = controllers.first(where: { $0.urls == urls }) {
            open.window?.makeKeyAndOrderFront(nil)
            return
        }
        let controller = FolderSizeWindowController(urls: urls)
        controllers.append(controller)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    private init(urls: [URL]) {
        self.urls = urls
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 120),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init(window: window)
        window.isReleasedWhenClosed = false
        let fileManager = FileManager.default
        let parent = urls[0].deletingLastPathComponent()
        window.title = urls.count == 1
            ? fileManager.displayName(atPath: urls[0].path)
            : L10n.format("Folders in %@", L10n.literal(fileManager.displayName(atPath: parent.path)))
        let icon = NSWorkspace.shared.icon(forFile: (urls.count == 1 ? urls[0] : parent).path)
        window.contentView = NSHostingView(rootView: FolderSizeView(urls: urls, icon: icon, close: { [weak window] in window?.close() })
            .environment(\.locale, AppLocalization.locale)
            .environment(\.layoutDirection, AppLocalization.layoutDirection))
        window.delegate = self
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func windowWillClose(_ notification: Notification) {
        Self.controllers.removeAll { $0 === self }
        // A folder another open size window also shows keeps calculating.
        let stillShown = Set(Self.controllers.flatMap(\.urls))
        for url in urls where !stillShown.contains(url) { FolderSizeCalculator.shared.cancel(url) }
    }
}

private struct FolderSizeView: View {
    let urls: [URL]
    let icon: NSImage
    let close: () -> Void

    var body: some View {
        // The scan counters are lock-protected, not observable, so re-read them while it runs.
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let calculator = FolderSizeCalculator.shared
            let total = urls.reduce(FolderSize(bytes: 0, items: 0)) { sum, url in
                let size = calculator.progress(for: url)
                return FolderSize(bytes: sum.bytes + (size?.bytes ?? 0), items: sum.items + (size?.items ?? 0))
            }
            let running = urls.contains { calculator.isCalculating(url: $0) }
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Image(nsImage: icon).resizable().frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ByteCountFormatter.string(fromByteCount: total.bytes, countStyle: .file))
                            .font(.title2.weight(.semibold))
                            .monospacedDigit()
                        HStack(spacing: 6) {
                            Text(L10n.items(total.items))
                            if running {
                                ProgressView().controlSize(.mini)
                                Text("Calculating…")
                            }
                        }
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                HStack {
                    Spacer()
                    if running {
                        Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                    } else {
                        Button("Done", action: close).keyboardShortcut(.defaultAction)
                    }
                }
            }
            .padding(20)
            .frame(width: 320)
        }
    }
}
