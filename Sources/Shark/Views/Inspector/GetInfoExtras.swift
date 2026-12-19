import SwiftUI
import AppKit

/// The editable half of Get Info: Comments, Locked and Open with for one item, or a summary with
/// batch Tags and Open with for several.
struct GetInfoExtras: View {
    let urls: [URL]
    let navigationState: NavigationState?

    @State private var comment = ""
    /// What is saved on disk, and for which item, so an edit can be flushed to the right file.
    @State private var savedComment = ""
    @State private var commentURL: URL?
    @FocusState private var commentFocused: Bool
    @State private var locked = false
    @State private var apps: [URL] = []
    @State private var defaultApp: URL?
    @State private var chosen: URL?
    @State private var message: String?

    private var single: URL? { urls.count == 1 ? urls[0] : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let url = single { singleRows(url) }
            openWithRows
            if let message {
                Text(message).font(.system(size: 11)).foregroundColor(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .task(id: urls) { reload() }
        .onDisappear { commitComment() }
    }

    @ViewBuilder private func singleRows(_ url: URL) -> some View {
        Text(L10n.text("Comments")).font(.system(size: 11)).foregroundColor(.secondary)
        TextField("", text: $comment, axis: .vertical)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 11))
            .lineLimit(1...4)
            .accessibilityLabel(L10n.text("Comments"))
            .focused($commentFocused)
            .onChange(of: commentFocused) { _, focused in if !focused { commitComment() } }
            .onSubmit { commitComment() }
        Toggle(L10n.text("Locked"), isOn: Binding(get: { locked }, set: { value in
            run { try FileInfoService.setLocked(value, on: url) }
            locked = FileInfoService.isLocked(url)
        }))
        .font(.system(size: 11))
    }

    @ViewBuilder private var openWithRows: some View {
        if urls.count > 1, let state = navigationState {
            let items = state.selectedItems
            Text(state.selectedTotalSize.map { L10n.format("%d items, %@", items.count, ByteCountFormatter.string(fromByteCount: $0, countStyle: .file)) } ?? L10n.items(items.count))
                .font(.system(size: 11, weight: .semibold))
            Text(FileInfoService.kindSummary(items)).font(.system(size: 11)).foregroundColor(.secondary)
        }
        if !apps.isEmpty {
            Text(L10n.text("Open with")).font(.system(size: 11)).foregroundColor(.secondary)
            Picker("", selection: Binding(get: { chosen ?? defaultApp ?? apps[0] }, set: { chosen = $0 })) {
                ForEach(apps, id: \.self) { Text(FileManager.default.displayName(atPath: $0.path)).tag($0) }
            }
            .labelsHidden()
            .accessibilityLabel(L10n.text("Open with"))
            HStack {
                Button(L10n.text("Open")) { openAll() }
                Button(L10n.text("Change All…")) { changeAll() }
            }
            .controlSize(.small)
        }
    }

    /// Saves an edited comment to the item it was loaded from. Runs on Return, focus loss, a new
    /// selection and when the panel closes, so typing is never silently dropped.
    private func commitComment() {
        guard let url = commentURL, comment != savedComment else { return }
        do {
            try FileInfoService.setComment(comment, on: url)
            savedComment = comment
        } catch {
            message = error.localizedDescription
        }
    }

    private func reload() {
        message = nil
        chosen = nil
        commitComment()   // the previous selection's edit, before `comment` is replaced
        let info = FileInfoService.apps(toOpen: urls)
        apps = info.apps
        defaultApp = info.defaultApp
        commentURL = single
        if let url = single {
            comment = FileInfoService.comment(of: url) ?? ""
            savedComment = comment
            locked = FileInfoService.isLocked(url)
        }
    }

    private func run(_ work: () throws -> Void) {
        do { try work(); message = nil } catch { message = error.localizedDescription }
    }

    private var selectedApp: URL? { chosen ?? defaultApp ?? apps.first }

    private func openAll() {
        guard let app = selectedApp else { return }
        NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error { Task { @MainActor in message = error.localizedDescription } }
        }
    }

    private func changeAll() {
        guard let app = selectedApp else { return }
        let types = Set(urls.compactMap(FileInfoService.contentType(of:))).map { $0.localizedDescription ?? $0.identifier }.sorted()
        let alert = NSAlert()
        alert.messageText = L10n.format("Always open these with %@?", FileManager.default.displayName(atPath: app.path))
        alert.informativeText = L10n.format("This changes the default app for every file of this kind: %@.", types.joined(separator: ", "))
        alert.addButton(withTitle: L10n.text("Change All"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Task {
            let failures = await FileInfoService.setDefaultApp(app, for: urls)
            message = failures.isEmpty ? nil : failures.sorted { $0.key.path < $1.key.path }
                .map { "\($0.key.lastPathComponent): \($0.value)" }.joined(separator: "\n")
            reload()
        }
    }
}
