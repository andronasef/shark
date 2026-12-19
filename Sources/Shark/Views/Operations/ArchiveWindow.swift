import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// An item dragged out of an archive window, read by Shark's own panes. Other apps take the file promise.
    static let sharkArchiveEntry = UTType(exportedAs: "org.shark.archive-entry")
}

extension ArchiveError {
    /// Fixed by asking for (another) password.
    var isPasswordProblem: Bool {
        switch self {
        case .needsPassword, .wrongPassword: return true
        default: return false
        }
    }
}

/// Asks for an archive's password; nil when the user cancels.
@MainActor
enum ArchivePasswordPrompt {
    static func ask(_ message: String) -> String? {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = L10n.text("Enter the password to extract it.")
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        alert.accessoryView = field
        alert.addButton(withTitle: L10n.text("OK"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.window.initialFirstResponder = field
        return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
    }
}

/// A window listing what is inside an archive, like WinRAR: open folders inside it, drag a file or folder out to
/// extract just that, Extract the selection or everything, and (ZIP, 7z, tar.gz, tar.xz) drop files in or delete.
@MainActor
final class ArchiveWindowController: NSWindowController, NSWindowDelegate {
    private static var controllers: [ArchiveWindowController] = []
    let model: ArchiveModel

    static func show(_ archive: URL) {
        let archive = archive.standardizedFileURL
        if let open = controllers.first(where: { $0.model.archive == archive }) {
            open.window?.makeKeyAndOrderFront(nil)
            return
        }
        let controller = ArchiveWindowController(archive: archive)
        controllers.append(controller)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        Task { await controller.model.load() }
    }

    /// The model of an open window for `archive`; a drag naming any other archive is refused.
    static func model(for archive: URL) -> ArchiveModel? {
        controllers.first { $0.model.archive == archive.standardizedFileURL }?.model
    }

    private init(archive: URL) {
        model = ArchiveModel(archive: archive)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 420),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        super.init(window: window)
        window.isReleasedWhenClosed = false
        window.title = archive.lastPathComponent
        window.representedURL = archive
        window.minSize = NSSize(width: 420, height: 240)
        window.contentView = NSHostingView(rootView: ArchiveView(model: model)
            .environment(\.locale, AppLocalization.locale)
            .environment(\.layoutDirection, AppLocalization.layoutDirection))
        window.delegate = self
        window.setFrameAutosaveName("ArchiveWindow")
        if !window.setFrameUsingName("ArchiveWindow") { window.center() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func windowWillClose(_ notification: Notification) {
        Self.controllers.removeAll { $0 === self }
    }
}

@MainActor @Observable
final class ArchiveModel {
    let archive: URL
    var entries: [ArchiveEntry] = []
    var folder = ""
    var selection = Set<String>()
    var busy = false
    var message: String?
    private(set) var password: String?
    var canEdit: Bool { ArchiveBrowser.canEdit(archive) }

    init(archive: URL) { self.archive = archive }

    var rows: [ArchiveEntry] { ArchiveBrowser.children(of: folder, in: entries) }
    var selectedRows: [ArchiveEntry] { rows.filter { selection.contains($0.id) } }
    private var anchor: String?

    /// Click selection for the Name cell, which takes clicks itself so the table's drag-select can't swallow a drag out.
    func click(_ entry: ArchiveEntry, command: Bool, shift: Bool) {
        let ids = rows.map(\.id)
        if shift, let from = anchor.flatMap(ids.firstIndex(of:)), let to = ids.firstIndex(of: entry.id) {
            let range = Set(ids[min(from, to)...max(from, to)])
            selection = command ? selection.union(range) : range
            return
        }
        if command {
            if selection.remove(entry.id) == nil { selection.insert(entry.id) }
        } else {
            selection = [entry.id]
        }
        anchor = entry.id
    }

    func load() async {
        if let listed = await run({ [archive] password in try await ArchiveBrowser.list(archive, password: password) }) {
            entries = listed
            if !folder.isEmpty, !entries.contains(where: { $0.path == folder && $0.isDirectory }) { folder = "" }
            selection.formIntersection(Set(rows.map(\.id)))
        }
    }

    /// Runs `operation`, asking for the password (again) while that is what stops it. Nil on failure or Cancel.
    func run<T>(_ operation: (String?) async throws -> T) async -> T? {
        busy = true
        defer { busy = false }
        message = nil
        while true {
            do {
                return try await operation(password)
            } catch let error as ArchiveError where error.isPasswordProblem {
                guard let entered = ArchivePasswordPrompt.ask(error.localizedDescription) else { return nil }
                password = entered
            } catch {
                message = error.localizedDescription
                return nil
            }
        }
    }

    func goUp() {
        guard !folder.isEmpty else { return }
        let left = folder
        folder = (folder as NSString).deletingLastPathComponent
        selection = [left]
    }

    /// A folder opens in place; a file is extracted to a private temporary folder and opened in its app.
    func open(_ ids: Set<String>) async {
        let chosen = rows.filter { ids.contains($0.id) }
        if chosen.count == 1, chosen[0].isDirectory {
            folder = chosen[0].path
            selection = []
            return
        }
        let files = chosen.filter { !$0.isDirectory }
        guard !files.isEmpty else { return }
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("Shark Archive Items/\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        if let urls = await run({ [archive] password in try await ArchiveBrowser.extract(files, from: archive, password: password, into: scratch) }) {
            for url in urls { NSWorkspace.shared.open(url) }
        }
    }

    /// The selection beside the archive, or with nothing selected the whole archive like Extract Here.
    func extract() async {
        let folderURL = archive.deletingLastPathComponent()
        let chosen = selectedRows
        if chosen.isEmpty {
            let done = await run { [archive] password in
                try await ArchiveExtractor.extract(archive, password: password) { _ in (.keepBoth, true) }
            }
            if done != nil { message = L10n.format("Extracted to “%@”.", L10n.literal(folderURL.lastPathComponent)) }
        } else if await run({ [archive] password in try await ArchiveBrowser.extract(chosen, from: archive, password: password, into: folderURL) }) != nil {
            message = L10n.format("Extracted to “%@”.", L10n.literal(folderURL.lastPathComponent))
        }
    }

    func deleteSelection() async {
        let chosen = selectedRows
        guard canEdit, !chosen.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = chosen.count == 1
            ? L10n.format("Delete “%@” from the archive?", L10n.literal(chosen[0].name))
            : L10n.format("Delete %d items from the archive?", chosen.count)
        alert.informativeText = L10n.text("This can’t be undone.")
        alert.addButton(withTitle: L10n.text("Delete")).hasDestructiveAction = true
        alert.addButton(withTitle: L10n.text("Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if await run({ [archive] password in try await ArchiveBrowser.rewrite(archive, password: password, removing: chosen.map(\.path)) }) != nil {
            selection = []
            await load()
        }
    }

    /// Files dropped in go into the folder being shown; a name already there is replaced after asking.
    func add(_ urls: [URL]) async {
        let urls = urls.filter(\.isFileURL)
        guard canEdit, !urls.isEmpty, !urls.contains(archive.standardizedFileURL) else { return }
        let existing = Set(rows.map(\.name))
        let clashes = urls.map(\.lastPathComponent).filter(existing.contains)
        if !clashes.isEmpty {
            let alert = NSAlert()
            alert.messageText = clashes.count == 1
                ? L10n.format("Replace “%@” in the archive?", L10n.literal(clashes[0]))
                : L10n.format("Replace %d items in the archive?", clashes.count)
            alert.addButton(withTitle: L10n.text("Replace"))
            alert.addButton(withTitle: L10n.text("Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        let folder = folder
        if await run({ [archive] password in try await ArchiveBrowser.rewrite(archive, password: password, adding: urls, into: folder) }) != nil {
            await load()
            selection = Set(urls.map { (folder.isEmpty ? "" : folder + "/") + $0.lastPathComponent })
        }
    }

    /// What a drag of `entry` carries: the selection when the entry is part of it, else just the entry.
    func dragItems(for entry: ArchiveEntry) -> [NSPasteboardWriting] {
        let dragged = selection.contains(entry.id) ? selectedRows : [entry]
        if !selection.contains(entry.id) { selection = [entry.id] }
        return dragged.map { ArchiveEntryPromiseProvider(archive: archive, entry: $0) }
    }

    /// Extracts one entry into `folder` for a drop, asking for the password if needed.
    func extractForDrop(_ entry: ArchiveEntry, into folder: URL) async throws -> URL {
        guard let urls = await run({ [archive] password in try await ArchiveBrowser.extract([entry], from: archive, password: password, into: folder) }),
              let url = urls.first else { throw CocoaError(.userCancelled) }
        return url
    }
}

/// What `org.shark.archive-entry` carries. No password: Shark finds it in the open archive window.
struct ArchiveDragPayload: Codable {
    var archive: String
    var path: String
    var isDirectory: Bool

    /// The entry extracted to a private temporary folder, for a drop on one of Shark's panes. Only archives shown in
    /// an archive window are read, so another app's crafted drag can't make Shark open anything.
    static func extracted(from data: Data) async throws -> URL {
        let payload = try JSONDecoder().decode(ArchiveDragPayload.self, from: data)
        let entry = ArchiveEntry(path: payload.path, isDirectory: payload.isDirectory, size: 0, modified: nil)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("Shark Archive Items/\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        return try await MainActor.run {
            guard let model = ArchiveWindowController.model(for: URL(fileURLWithPath: payload.archive)) else { throw CocoaError(.fileReadNoPermission) }
            return model
        }.extractForDrop(entry, into: scratch)
    }
}

/// One archive entry on the drag pasteboard: a file promise for Finder and other apps, plus Shark's own type.
final class ArchiveEntryPromiseProvider: NSFilePromiseProvider {
    private var payload: Data?
    /// NSFilePromiseProvider.delegate is weak, so the provider owns its delegate.
    private var promiseDelegate: ArchiveEntryPromiseDelegate?

    convenience init(archive: URL, entry: ArchiveEntry) {
        let delegate = ArchiveEntryPromiseDelegate(archive: archive, entry: entry)
        let type: UTType = entry.isDirectory ? .folder : UTType(filenameExtension: (entry.name as NSString).pathExtension) ?? .data
        self.init(fileType: type.identifier, delegate: delegate)
        promiseDelegate = delegate
        payload = try? JSONEncoder().encode(ArchiveDragPayload(archive: archive.path, path: entry.path, isDirectory: entry.isDirectory))
    }

    override func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        super.writableTypes(for: pasteboard) + [NSPasteboard.PasteboardType(UTType.sharkArchiveEntry.identifier)]
    }

    override func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
        if type.rawValue == UTType.sharkArchiveEntry.identifier { return payload }
        return super.pasteboardPropertyList(forType: type)
    }
}

final class ArchiveEntryPromiseDelegate: NSObject, NSFilePromiseProviderDelegate, @unchecked Sendable {
    private let archive: URL
    private let entry: ArchiveEntry
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
        return queue
    }()

    init(archive: URL, entry: ArchiveEntry) {
        self.archive = archive
        self.entry = entry
    }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String) -> String { entry.name }

    func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue { queue }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL,
                             completionHandler: @escaping @Sendable (Error?) -> Void) {
        let archive = archive, entry = entry
        Task { @MainActor in
            do {
                guard let model = ArchiveWindowController.model(for: archive) else { throw CocoaError(.fileReadNoPermission) }
                let landed = try await model.extractForDrop(entry, into: url.deletingLastPathComponent())
                if landed.standardizedFileURL != url.standardizedFileURL { try FileManager.default.moveItem(at: landed, to: url) }
                completionHandler(nil)
            } catch {
                completionHandler(error)
            }
        }
    }
}

private struct ArchiveView: View {
    @Bindable var model: ArchiveModel
    @State private var dropTargeted = false
    @State private var clicks = DoubleClickTracker()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { model.goUp() } label: { Image(systemName: "chevron.up") }
                    .disabled(model.folder.isEmpty)
                    .help(L10n.text("Enclosing Folder"))
                Text(([model.archive.lastPathComponent] + model.folder.split(separator: "/").map(String.init)).joined(separator: " › "))
                    .lineLimit(1).truncationMode(.head)
                    .foregroundStyle(.secondary)
                Spacer()
                if model.busy { ProgressView().controlSize(.small) }
                Button(model.selection.isEmpty ? L10n.text("Extract All") : L10n.text("Extract"), systemImage: "tray.and.arrow.up") {
                    Task { await model.extract() }
                }
                .disabled(model.busy)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            Divider()
            Table(model.rows, selection: $model.selection) {
                TableColumn(L10n.text("Name")) { entry in
                    HStack(spacing: 6) {
                        Image(nsImage: icon(for: entry)).resizable().frame(width: 16, height: 16)
                        Text(entry.name).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .pasteboardDragSource { model.dragItems(for: entry) }
                    .onTapGesture {
                        if clicks.isDoubleClick(on: URL(fileURLWithPath: "/" + entry.id)) {
                            Task { await model.open([entry.id]) }
                        } else {
                            model.click(entry, command: NSEvent.clickModifiers.contains(.command),
                                        shift: NSEvent.clickModifiers.contains(.shift))
                        }
                    }
                }
                TableColumn(L10n.text("Size")) { entry in
                    Text(entry.isDirectory ? "--" : ByteCountFormatter.string(fromByteCount: entry.size, countStyle: .file))
                        .foregroundStyle(.secondary).monospacedDigit()
                }
                .width(min: 60, ideal: 90, max: 140)
                TableColumn(L10n.text("Date Modified")) { entry in
                    Text(entry.modified.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "--")
                        .foregroundStyle(.secondary)
                }
                .width(min: 100, ideal: 160, max: 220)
            }
            .contextMenu(forSelectionType: String.self) { ids in
                if !ids.isEmpty {
                    Button(L10n.text("Open"), systemImage: "arrow.up.forward.app") { Task { await model.open(ids) } }
                    Button(L10n.text("Extract"), systemImage: "tray.and.arrow.up") {
                        model.selection = ids
                        Task { await model.extract() }
                    }
                    if model.canEdit {
                        Divider()
                        Button(L10n.text("Delete from Archive…"), systemImage: "trash") {
                            model.selection = ids
                            Task { await model.deleteSelection() }
                        }
                    }
                }
            } primaryAction: { ids in
                Task { await model.open(ids) }
            }
            .onDeleteCommand { Task { await model.deleteSelection() } }
            .overlay {
                if dropTargeted { RoundedRectangle(cornerRadius: 4).stroke(Color.accentColor, lineWidth: 3).padding(2) }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard model.canEdit else { return false }
                Task { await model.add(urls) }
                return true
            } isTargeted: { dropTargeted = $0 && model.canEdit }
            Divider()
            HStack(spacing: 6) {
                Text(L10n.items(model.rows.count))
                if !model.canEdit {
                    Text("•")
                    Text(L10n.text("Read only"))
                }
                if let message = model.message {
                    Text("•")
                    Text(message).lineLimit(1).truncationMode(.middle)
                }
                Spacer()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
        }
    }

    private func icon(for entry: ArchiveEntry) -> NSImage {
        NSWorkspace.shared.icon(for: entry.isDirectory ? .folder : UTType(filenameExtension: (entry.name as NSString).pathExtension) ?? .data)
    }
}
