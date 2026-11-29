import Foundation
@preconcurrency import OilFindCore

/// Shark's own index of every file name on the startup disk, so name searches answer instantly
/// whether or not Spotlight is indexing. Built on Oil Find's engine
/// (https://github.com/oil-oil/oil-find, MIT License, © Lin Zhihuang): one scan with
/// `getattrlistbulk`, then FSEvents keep it current and a relaunch replays only what changed.
final class NameIndex: @unchecked Sendable {
    static let shared = NameIndex()

    private let manager: IndexManager
    private let queue = DispatchQueue(label: "com.increasinglabs.shark.name-index", qos: .userInitiated)

    private init() {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Shark", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        manager = IndexManager(config: .standard(), dbURL: folder.appendingPathComponent("names.oilfind"), settingsDefaults: nil)
    }

    /// Scans only with Full Disk Access: without it, walking the disk raises a privacy prompt per
    /// protected folder and stalls file access until each one is answered. Search then stays on Spotlight.
    func start() {
        guard Self.hasFullDiskAccess() else { return }
        manager.start()
    }

    /// The same probe Oil Find uses: the user's TCC database opens only with Full Disk Access.
    static func hasFullDiskAccess() -> Bool {
        let home = NSHomeDirectory()
        let descriptor = open(home + "/Library/Application Support/com.apple.TCC/TCC.db", O_RDONLY)
        if descriptor >= 0 { close(descriptor); return true }
        guard errno == ENOENT else { return false }
        return (try? FileManager.default.contentsOfDirectory(atPath: home + "/Library/Safari")) != nil
    }

    func stop() {
        guard manager.state != .idle else { return }
        manager.saveNow(); manager.stop()
    }

    /// True once the first scan (or the saved index) is loaded.
    var isReady: Bool { manager.state == .ready && manager.store != nil }

    /// True when `url` is on the disk the index covers (the startup disk).
    static func covers(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.volumeIsRootFileSystemKey]).volumeIsRootFileSystem) ?? false
    }

    /// Paths whose names match `text`, best match first, only under `root` when given.
    /// Hidden items are left out unless `showHidden`; package contents always are. `nil` while not ready.
    func search(_ text: String, under root: URL?, showHidden: Bool, limit: Int = 2_000) async -> [String]? {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: self.searchNow(text, under: root, showHidden: showHidden, limit: limit)) }
        }
    }

    private func searchNow(_ text: String, under root: URL?, showHidden: Bool, limit: Int) -> [String]? {
        guard let store = manager.store, manager.state == .ready,
              let result = Searcher.search(Query.parse(text), in: store) else { return nil }
        let prefix = root.map { $0.standardizedFileURL.path.hasSuffix("/") ? $0.standardizedFileURL.path : $0.standardizedFileURL.path + "/" }
        var skip = SiftFlag.inPackage
        if !showHidden { skip |= SiftFlag.hidden }
        return store.read {
            var paths: [String] = []
            for id in result.items where store.isLive(id) && store.flags[Int(id)] & skip == 0 {
                let path = store.path(id)
                if let prefix, !path.hasPrefix(prefix) { continue }
                paths.append(path)
                if paths.count == limit { break }
            }
            return paths
        }
    }
}
