import Foundation

/// Where the toolbar search looks. `.folder` is the instant name filter of the listing.
public enum SearchScope: String, CaseIterable, Identifiable, Sendable, Codable {
    case folder, subfolders, thisMac

    /// The toolbar search starts here: this folder and everything inside it.
    public static let standard: SearchScope = .subfolders
    /// What the toolbar's scope menu offers; `.folder` stays for ⌘F's filter and older Smart Folders.
    public static let toolbarChoices: [SearchScope] = [.subfolders, .thisMac]

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .folder: return L10n.text("This Folder")
        case .subfolders: return L10n.text("Subfolders")
        case .thisMac: return L10n.text("This Mac")
        }
    }
}

public enum SearchPredicates {
    /// Spotlight predicate: file names always, plus text contents unless `nameOnly`.
    static func spotlight(for text: String, nameOnly: Bool) -> NSPredicate {
        let name = NSPredicate(format: "%K CONTAINS[cd] %@", NSMetadataItemFSNameKey, text)
        if nameOnly { return name }
        return NSCompoundPredicate(orPredicateWithSubpredicates: [
            name,
            NSPredicate(format: "kMDItemTextContent CONTAINS[cd] %@", text),
        ])
    }

    static func tag(_ name: String) -> NSPredicate {
        NSPredicate(format: "kMDItemUserTags == %@", name)
    }

    /// Anything ever used. Spotlight keeps `kMDItemLastUsedDate` for anything opened in an app.
    static func recents() -> NSPredicate {
        NSPredicate(format: "kMDItemLastUsedDate >= %@", Date.distantPast as NSDate)
    }

    /// Same matching rule as the instant filter, for the folder walk.
    static func matches(name: String, text: String) -> Bool {
        name.localizedStandardContains(text)
    }
}

/// Whether Spotlight can answer for the volume holding `url`. Network and unindexed volumes give
/// nothing (or stale) results, so Subfolders falls back to walking the folder.
public enum SpotlightIndex {
    public static func isIndexed(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.volumeURLKey, .volumeIsLocalKey, .volumeIsRootFileSystemKey]),
              let volume = values.volume else { return true }
        if values.volumeIsRootFileSystem == true { return true }
        guard values.volumeIsLocal == true else { return false }
        return FileManager.default.fileExists(atPath: volume.appendingPathComponent(".Spotlight-V100").path)
    }
}

/// A live Spotlight query. Results stream in through `onResults` (paths, best match first) and
/// `onFinish` fires once the first full gather is done, with the number of paths it delivered.
/// Updates keep arriving until `stop()`.
@MainActor
final class SpotlightSearch {
    private let query = NSMetadataQuery()
    private var observers: [NSObjectProtocol] = []

    var onResults: (([String]) -> Void)?
    var onFinish: ((Int) -> Void)?
    /// Only the first results (in the query's sort order) are read; Recents needs only the newest.
    var resultLimit = Int.max
    /// The last list sent, so a live update that changes nothing in view sends nothing.
    private var lastPaths: [String]?

    func start(predicate: NSPredicate, scopeURL: URL?, sortKey: String = NSMetadataQueryResultContentRelevanceAttribute, ascending: Bool = false) {
        query.predicate = predicate
        query.searchScopes = scopeURL.map { [$0] } ?? [NSMetadataQueryIndexedLocalComputerScope]
        query.sortDescriptors = [NSSortDescriptor(key: sortKey, ascending: ascending)]
        query.notificationBatchingInterval = 0.3
        let center = NotificationCenter.default
        for name in [NSNotification.Name.NSMetadataQueryDidUpdate, .NSMetadataQueryGatheringProgress] {
            observers.append(center.addObserver(forName: name, object: query, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.publish() }
            })
        }
        observers.append(center.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: query, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let count = self?.publish() { self?.onFinish?(count) } }
        })
        // A query that cannot start never finishes: report it as finished with nothing.
        guard query.start() else {
            let finish = onFinish
            stop()
            finish?(0)
            return
        }
    }

    @discardableResult
    private func publish() -> Int {
        query.disableUpdates()
        defer { query.enableUpdates() }
        // Reading `results` bridges every match, thousands for Recents, on each 0.3 s update.
        let total = query.resultCount
        let paths = (0..<min(total, resultLimit)).compactMap {
            (query.result(at: $0) as? NSMetadataItem)?.value(forAttribute: NSMetadataItemPathKey) as? String
        }
        if paths != lastPaths {
            lastPaths = paths
            onResults?(paths)
        }
        return total
    }

    func stop() {
        query.stop()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        onResults = nil
        onFinish = nil
    }
}

/// Stand-in for Spotlight when it returns nothing for Recents or a tag: reads Desktop, Documents and
/// Downloads file by file. Hidden items, packages and build folders are skipped, so Library and app
/// bundles are never walked. Newest access date first.
enum WorkingFolderScan {
    static let skippedFolders: Set<String> = ["node_modules", "DerivedData", "Pods", "build", ".build"]

    static var roots: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return ["Desktop", "Documents", "Downloads"].map { home.appendingPathComponent($0, isDirectory: true) }
    }

    /// Runs off the main thread; returns early with nothing once the surrounding task is cancelled.
    static func scan(roots: [URL] = WorkingFolderScan.roots, accept: (URL, URLResourceValues) -> Bool) -> [URL] {
        scanDated(roots: roots, accept: accept).map(\.url)
    }

    /// `scan`, with each file's access date.
    static func scanDated(roots: [URL] = WorkingFolderScan.roots, accept: (URL, URLResourceValues) -> Bool) -> [(url: URL, used: Date)] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .contentAccessDateKey]
        var found: [(url: URL, used: Date)] = []
        for root in roots {
            guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys),
                                                              options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            var visited = 0
            while let url = walker.nextObject() as? URL {
                visited += 1
                if visited % 200 == 0, Task.isCancelled { return [] }
                guard let values = try? url.resourceValues(forKeys: keys) else { continue }
                if values.isDirectory == true, skippedFolders.contains(url.lastPathComponent) { walker.skipDescendants(); continue }
                if accept(url, values) { found.append((url, values.contentAccessDate ?? .distantPast)) }
            }
        }
        return found.sorted { $0.used > $1.used }
    }
}

/// Name-only walk for folders Spotlight does not index. Cancellable; reports how many items it
/// has looked at, since the total is unknown until the walk is over.
public enum FolderWalk {
    public static func run(root: URL, text: String, showHidden: Bool,
                           accept: (@Sendable (URL) -> Bool)? = nil,
                           onMatches: @escaping @Sendable ([URL]) -> Void,
                           onProgress: @escaping @Sendable (Int) -> Void) async {
        let task = Task.detached(priority: .userInitiated) {
            walk(root: root, text: text, showHidden: showHidden, accept: accept, onMatches: onMatches, onProgress: onProgress)
        }
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    private static func walk(root: URL, text: String, showHidden: Bool, accept: (@Sendable (URL) -> Bool)?,
                             onMatches: @Sendable ([URL]) -> Void, onProgress: @Sendable (Int) -> Void) {
        let options: FileManager.DirectoryEnumerationOptions = showHidden ? [] : [.skipsHiddenFiles]
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: options) else { return }
        var visited = 0
        var batch: [URL] = []
        while let url = walker.nextObject() as? URL {
            visited += 1
            if visited % 500 == 0 {
                if Task.isCancelled { return }
                if !batch.isEmpty { onMatches(batch); batch = [] }
                onProgress(visited)
            }
            if let accept { if accept(url) { batch.append(url) } }
            else if SearchPredicates.matches(name: url.lastPathComponent, text: text) { batch.append(url) }
        }
        if !batch.isEmpty { onMatches(batch) }
        onProgress(visited)
    }
}
