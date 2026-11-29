import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// AirDrop, Print and the system Services menu for the selected files.
@MainActor
enum SystemFileActions {
    // MARK: AirDrop

    static func canAirDrop(_ urls: [URL]) -> Bool {
        !urls.isEmpty && NSSharingService(named: .sendViaAirDrop)?.canPerform(withItems: urls) == true
    }

    /// Opens the normal macOS AirDrop receiver chooser for the files.
    static func airDrop(_ urls: [URL]) {
        guard canAirDrop(urls), let service = NSSharingService(named: .sendViaAirDrop) else { return }
        service.perform(withItems: urls)
    }

    /// The sidebar AirDrop row, without leaving Shark: selected files go straight to the receiver chooser;
    /// with nothing selected, Shark asks which files to send.
    static func airDropFromSidebar(selection: [URL]) {
        if canAirDrop(selection) { airDrop(selection); return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = L10n.text("AirDrop")
        panel.message = L10n.text("Choose the files to send with AirDrop.")
        let send: (NSApplication.ModalResponse) -> Void = { response in
            if response == .OK { airDrop(panel.urls) }
        }
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            panel.beginSheetModal(for: window, completionHandler: send)
        } else {
            send(panel.runModal())
        }
    }

    /// Apple's AirDrop window, for receiving or changing who can see this Mac.
    static func openAirDropWindow() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app/Contents/Applications/AirDrop.app"))
    }

    // MARK: Print

    enum Printable { case pdf, image, text }

    static func printable(_ url: URL) -> Printable? {
        guard let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType else { return nil }
        if type.conforms(to: .pdf) { return .pdf }
        // Type only: decoding here would run for every menu build. `printOperation` rejects an unreadable image.
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .plainText) || type.conforms(to: .sourceCode) { return .text }
        return nil
    }

    static func canPrint(_ urls: [URL]) -> Bool { !urls.isEmpty && urls.allSatisfy { printable($0) != nil } }

    /// Prints each file through the system print panel, one after another. Returns the files that
    /// could not be prepared.
    @discardableResult
    static func print(_ urls: [URL]) -> [URL] {
        var failed: [URL] = []
        for url in urls {
            guard let operation = printOperation(for: url) else { failed.append(url); continue }
            operation.jobTitle = url.lastPathComponent
            operation.run()
        }
        if !failed.isEmpty { NSSound.beep() }   // every caller ignores the list, so the one place that knows says so
        return failed
    }

    private static func printOperation(for url: URL) -> NSPrintOperation? {
        switch printable(url) {
        case .pdf:
            return PDFDocument(url: url)?.printOperation(for: .shared, scalingMode: .pageScaleToFit, autoRotate: true)
        case .image:
            guard let image = NSImage(contentsOf: url) else { return nil }
            let view = NSImageView(frame: NSRect(origin: .zero, size: image.size))
            view.image = image
            return NSPrintOperation(view: view)
        case .text:
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 468, height: 648))
            view.string = text
            view.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
            return NSPrintOperation(view: view)
        case nil:
            return nil
        }
    }

    /// A text field, editor or the terminal has focus, so ⌘P and Services belong to it, not the files.
    static var textHasFocus: Bool {
        let responder = NSApp.keyWindow?.firstResponder
        return responder is NSText || responder is SharkTerminalView
    }

    /// ⌘P: prints the selected files, unless a text field or editor has focus, where it prints that.
    static func printSelection(_ urls: [URL]) {
        if textHasFocus {
            NSApp.sendAction(#selector(NSView.printView(_:)), to: nil, from: nil)
        } else if canPrint(urls) {
            print(urls)
        } else {
            NSSound.beep()
        }
    }
}

/// Lets the system Services menu act on the selected files: macOS asks the responder chain which
/// object can supply file URLs, and this one answers with the selection when no text is being edited.
final class FileServicesResponder: NSResponder, @preconcurrency NSServicesMenuRequestor {
    var selection: () -> [URL] = { [] }

    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?, returnType: NSPasteboard.PasteboardType?) -> Any? {
        let editingText = SystemFileActions.textHasFocus
        if sendType == .fileURL, returnType == nil, !editingText, !selection().isEmpty { return self }
        return super.validRequestor(forSendType: sendType, returnType: returnType)
    }

    func writeSelection(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        let urls = selection()
        guard !urls.isEmpty else { return false }
        pboard.clearContents()
        return pboard.writeObjects(urls as [NSURL])
    }
}

/// Puts a `FileServicesResponder` into its window's responder chain.
struct FileServicesInstaller: NSViewRepresentable {
    let selection: () -> [URL]

    func makeNSView(context: Context) -> NSView {
        NSApp.registerServicesMenuSendTypes([.fileURL], returnTypes: [])
        return InstallerView()
    }

    func updateNSView(_ view: NSView, context: Context) { (view as? InstallerView)?.selection = selection }

    final class InstallerView: NSView {
        var selection: () -> [URL] = { [] }
        private let responder = FileServicesResponder()
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        /// Walks the window's chain, so a responder is never linked twice (that would be a cycle).
        private func isLinked(in window: NSWindow) -> Bool {
            var next = window.nextResponder
            while let current = next { if current === responder { return true }; next = current.nextResponder }
            return false
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if let window, isLinked(in: window) {
                var holder: NSResponder = window
                while let next = holder.nextResponder {
                    if next === responder { holder.nextResponder = responder.nextResponder; break }
                    holder = next
                }
                responder.nextResponder = nil
            }
            super.viewWillMove(toWindow: newWindow)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, !isLinked(in: window) else { return }
            responder.selection = { [weak self] in self?.selection() ?? [] }
            responder.nextResponder = window.nextResponder
            window.nextResponder = responder
        }
    }
}
