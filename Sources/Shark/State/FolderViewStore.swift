import Foundation
import os

extension ViewMode: Codable {}
extension SortField: Codable {}
extension GroupField: Codable {}

/// Decodes a value, or nil when it doesn't decode, so one unreadable entry in a saved list or map is skipped
/// instead of losing everything (a view or field renamed in a later Shark, or a file run by an older one).
struct Lenient<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
}

extension FileManager {
    /// Keeps a settings file that could not be read beside itself as "name.unreadable", so the next save
    /// doesn't overwrite what someone may still want back.
    func setAsideUnreadable(_ url: URL) {
        let aside = url.appendingPathExtension("unreadable")
        try? removeItem(at: aside)
        try? moveItem(at: url, to: aside)
    }
}

/// What a folder remembers about how it is shown. List column layout stays window-wide.
struct FolderViewSettings: Codable, Equatable, Sendable {
    var viewMode: ViewMode
    var sortField: SortField
    var sortAscending: Bool
    var iconSize: CGFloat
    var groupField: GroupField
}

/// View settings per folder, in `Application Support/Shark/folder-views.json`. Local folders are keyed by
/// standardized path, server folders by `user@host[:port]:/path` (never a password). Keeps the most recently
/// used `capacity` entries.
@MainActor
public final class FolderViewStore {
    /// Nil until the app sets it, so unit tests never read or write the user's real file.
    public static var shared: FolderViewStore?
    static let didReset = Notification.Name("FolderViewStore.didReset")

    private struct Entry: Codable {
        var settings: FolderViewSettings
        var used: Int
    }

    private let fileURL: URL
    private let defaults: UserDefaults
    private let capacity: Int
    private var entries: [String: Entry] = [:]
    private var tick = 0
    private var saveTask: Task<Void, Never>?
    private let logger = Logger(subsystem: "Shark", category: "FolderViews")

    var count: Int { entries.count }

    init(
        fileURL: URL = URL.applicationSupportDirectory.appending(path: "Shark/folder-views.json"),
        defaults: UserDefaults = .standard,
        capacity: Int = 1000
    ) {
        self.fileURL = fileURL
        self.defaults = defaults
        self.capacity = capacity
        guard let data = try? Data(contentsOf: fileURL) else { return }
        do {
            entries = try JSONDecoder().decode([String: Lenient<Entry>].self, from: data).compactMapValues(\.value)
        } catch {
            logger.error("Folder views load failed: \(error, privacy: .public); starting empty")
            FileManager.default.setAsideUnreadable(fileURL)
            return
        }
        tick = entries.values.map(\.used).max() ?? 0
        while entries.count > capacity { evictOldest() }
    }

    /// The store key of a folder, nil for anything that is not a real folder (and for a server home not yet resolved).
    /// A server key comes from `SFTPLocation`, which has no password, never from the URL text.
    nonisolated static func key(for url: URL) -> String? {
        #if Sparkle
        if url.scheme?.lowercased() == "sftp" {
            guard let location = SFTPLocation(url: url), !location.isHome else { return nil }
            return "sftp://" + location.displayPath
        }
        #endif
        return url.isFileURL ? url.standardizedFileURL.path : nil
    }

    func settings(for key: String) -> FolderViewSettings? {
        guard entries[key] != nil else { return nil }
        tick += 1
        entries[key]?.used = tick // in memory only; saved with the next write
        return entries[key]?.settings
    }

    func set(_ settings: FolderViewSettings, for key: String) {
        tick += 1
        entries[key] = Entry(settings: settings, used: tick)
        while entries.count > capacity { evictOldest() }
        scheduleSave()
    }

    private func evictOldest() {
        if let oldest = entries.min(by: { $0.value.used < $1.value.used })?.key { entries[oldest] = nil }
    }

    /// A folder renamed or moved: its entry and its subfolders' entries go with it.
    func move(from: URL, to: URL) {
        guard let fromKey = Self.key(for: from), let toKey = Self.key(for: to), fromKey != toKey else { return }
        let prefix = fromKey + "/"
        var moved: [(String, Entry)] = []
        for (key, entry) in entries where key == fromKey || key.hasPrefix(prefix) {
            moved.append((toKey + key.dropFirst(fromKey.count), entry))
            entries[key] = nil
        }
        guard !moved.isEmpty else { return }
        for (key, entry) in moved { entries[key] = entry }
        scheduleSave()
    }

    /// Follows a recorded file action, or its reversal for Undo.
    func follow(_ action: FileUndoAction, undoing: Bool = false) {
        switch action {
        case .move(let pairs), .batchRename(let pairs):
            for pair in undoing ? pairs.reversed() : pairs { relocate(pair.source, pair.destination, undoing) }
        case .rename(let original, let current):
            relocate(original, current, undoing)
        case .batch(_, let actions):
            for inner in undoing ? actions.reversed() : actions { follow(inner, undoing: undoing) }
        default:
            break
        }
    }

    private func relocate(_ source: URL, _ destination: URL, _ undoing: Bool) {
        if undoing { move(from: destination, to: source) } else { move(from: source, to: destination) }
    }

    var globalDefault: FolderViewSettings {
        let size = defaults.double(forKey: "defaultIconSize")
        return FolderViewSettings(
            viewMode: DefaultViewModeSetting.preferredViewMode(in: defaults),
            sortField: defaults.string(forKey: "defaultSortField").flatMap(SortField.init(rawValue:)) ?? .name,
            sortAscending: defaults.object(forKey: "defaultSortAscending") as? Bool ?? true,
            iconSize: size == 0 ? 80 : min(192, max(48, CGFloat(size))),
            groupField: defaults.string(forKey: "defaultGroupField").flatMap(GroupField.init(rawValue:)) ?? .none)
    }

    func useAsDefaults(_ settings: FolderViewSettings) {
        let mode = DefaultViewModeSetting.allCases.first { $0.viewMode == settings.viewMode } ?? .list
        defaults.set(mode.rawValue, forKey: "defaultViewMode")
        defaults.set(settings.sortField.rawValue, forKey: "defaultSortField")
        defaults.set(settings.sortAscending, forKey: "defaultSortAscending")
        defaults.set(Double(settings.iconSize), forKey: "defaultIconSize")
        defaults.set(settings.groupField.rawValue, forKey: "defaultGroupField")
    }

    /// Forgets every folder, so all of them show the defaults, and tells open panes.
    func resetAll() {
        entries.removeAll()
        saveNow()
        NotificationCenter.default.post(name: Self.didReset, object: self)
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            saveNow()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(entries).write(to: fileURL, options: .atomic)
        } catch {
            logger.error("Folder views save failed: \(error, privacy: .public)")
        }
    }
}
