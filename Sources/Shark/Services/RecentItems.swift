import CoreServices
import Foundation

/// What Recents lists: files opened and folders visited in Shark, merged with what macOS says was used
/// last (Spotlight's last-used date, or file access dates when Spotlight is off). No time limit; the
/// newest `limit` items win.
public enum RecentItems {
    public static let limit = 100
    static let defaultsKey = "recents.history.v1"

    public struct Entry: Codable, Equatable, Sendable {
        public let path: String
        public let used: Date
    }

    /// Shark's own history, newest first.
    public static func history(_ defaults: UserDefaults = .standard) -> [Entry] {
        guard let data = defaults.data(forKey: defaultsKey) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    /// The history without items deleted or moved since.
    static func existingHistory() -> [Entry] {
        history().filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    public static func record(_ url: URL, at date: Date = Date(), defaults: UserDefaults = .standard) {
        // A file on a server is not on this Mac, so there is nothing to list or reopen later.
        guard url.isFileURL else { return }
        let path = url.standardizedFileURL.path
        let entries = [Entry(path: path, used: date)] + history(defaults).filter { $0.path != path }
        defaults.set(try? JSONEncoder().encode(Array(entries.prefix(limit))), forKey: defaultsKey)
    }

    /// One list, newest first, each path once (at its newest date), cut to `limit`.
    public static func merge(_ lists: [Entry]..., limit: Int = RecentItems.limit) -> [String] {
        var newest: [String: Date] = [:]
        for entry in lists.joined() where entry.used > newest[entry.path] ?? .distantPast {
            newest[entry.path] = entry.used
        }
        return newest.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(limit).map(\.key)
    }

    /// Spotlight's last-used date for a path Spotlight returned.
    static func lastUsed(_ path: String) -> Date? {
        guard let item = MDItemCreate(kCFAllocatorDefault, path as CFString) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }
}
