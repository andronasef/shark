import AppKit
import Observation

/// A saved deep search: only the definition is stored, results are always live.
struct SmartFolder: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var query: String
    var scope: SearchScope
    /// The folder a Subfolders search was started in; nil for This Mac.
    var rootPath: String?
    var nameOnly: Bool

    var rootURL: URL? { rootPath.map { URL(fileURLWithPath: $0) } }
    var rootIsMissing: Bool {
        guard let rootURL else { return false }
        var isDirectory: ObjCBool = false
        return !(FileManager.default.fileExists(atPath: rootURL.path, isDirectory: &isDirectory) && isDirectory.boolValue)
    }
}

@MainActor
@Observable
final class SmartFolderStore {
    static let shared = SmartFolderStore()
    private(set) var items: [SmartFolder]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let key = "sidebar.smartFolders.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        items = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([SmartFolder].self, from: $0) } ?? []
    }

    func add(_ folder: SmartFolder) { items.append(folder); save() }

    func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].name = trimmed
        save()
    }

    func remove(_ id: UUID) { items.removeAll { $0.id == id }; save() }

    private func save() {
        if let data = try? JSONEncoder().encode(items) { defaults.set(data, forKey: key) }
    }

    /// Asks for a name in a small alert; nil when cancelled or left empty.
    static func askName(title: String, initial: String) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        let field = NSTextField(string: initial)
        field.frame = NSRect(x: 0, y: 0, width: 280, height: 24)
        alert.accessoryView = field
        alert.addButton(withTitle: L10n.text("Save"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }
}
