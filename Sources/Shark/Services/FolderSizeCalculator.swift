import Foundation
import Observation

/// Total bytes and entry count of a folder tree.
public struct FolderSize: Sendable, Equatable {
    public var bytes: Int64
    public var items: Int
}

/// Live counter a scan updates from its background task and the UI reads on a timer.
final class FolderSizeProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var bytes: Int64 = 0
    private var items = 0

    func record(bytes: Int64) {
        lock.lock(); defer { lock.unlock() }
        self.bytes += bytes
        items += 1
    }

    var current: FolderSize {
        lock.lock(); defer { lock.unlock() }
        return FolderSize(bytes: bytes, items: items)
    }
}

@Observable
@MainActor
public final class FolderSizeCalculator {
    public static let shared = FolderSizeCalculator()

    private var cache: [URL: FolderSize] = [:]
    private var calculating: Set<URL> = []
    @ObservationIgnored private var requests: [URL: UUID] = [:]
    /// How many places (Disk Usage, size windows) asked for a folder still calculating: cancelling stops it only
    /// once none of them wants it any more.
    @ObservationIgnored private var requesters: [URL: Int] = [:]
    @ObservationIgnored private var progresses: [URL: FolderSizeProgress] = [:]
    @ObservationIgnored private var running: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var queue: [URL] = []
    @ObservationIgnored private var queueIndex = 0
    private let concurrency: Int
    private let scan: @Sendable (URL, FolderSizeProgress) async -> Int64?

    public init() {
        concurrency = 2
        scan = { url, progress in await Self.computeSize(of: url, progress: progress) }
    }

    init(concurrency: Int, scan: @escaping @Sendable (URL, FolderSizeProgress) async -> Int64?) {
        self.concurrency = max(1, concurrency)
        self.scan = scan
    }

    isolated deinit {
        for task in running.values { task.cancel() }
    }

    public func size(for url: URL) -> Int64? {
        cache[url.standardizedFileURL]?.bytes
    }

    /// Live counters while `url` is calculating, else its cached total.
    public func progress(for url: URL) -> FolderSize? {
        let stdURL = url.standardizedFileURL
        if calculating.contains(stdURL), let live = progresses[stdURL] { return live.current }
        return cache[stdURL]
    }

    /// Withdraws one request for `url`; the calculation stops when no other requester still wants it.
    /// A finished result stays cached.
    public func cancel(_ url: URL) {
        let stdURL = url.standardizedFileURL
        guard requests[stdURL] != nil else { return }
        let remaining = (requesters[stdURL] ?? 1) - 1
        guard remaining <= 0 else { requesters[stdURL] = remaining; return }
        requesters.removeValue(forKey: stdURL)
        guard let id = requests.removeValue(forKey: stdURL) else { return }
        running[id]?.cancel()
        calculating.remove(stdURL)
        progresses.removeValue(forKey: stdURL)
    }

    public func isCalculating(url: URL) -> Bool {
        calculating.contains(url.standardizedFileURL)
    }

    public func requestSize(for url: URL) {
        let stdURL = url.standardizedFileURL
        requesters[stdURL, default: 0] += 1
        // A repeat request recalculates: the folder may have changed since the cached size.
        if calculating.contains(stdURL) {
            return
        }

        calculating.insert(stdURL)
        requests[stdURL] = UUID()
        progresses[stdURL] = FolderSizeProgress()
        queue.append(stdURL)
        drain()
    }

    private func drain() {
        while running.count < concurrency, queueIndex < queue.count {
            let url = queue[queueIndex]
            queueIndex += 1
            // A folder cancelled and asked for again is queued twice; its second turn must not start a second scan.
            guard let id = requests[url], running[id] == nil, let progress = progresses[url] else { continue }
            let scan = scan
            running[id] = Task { [weak self] in
                let size = await scan(url, progress)
                self?.finish(url: url, id: id, size: Task.isCancelled ? nil : size, items: progress.current.items)
            }
        }
        if queueIndex == queue.count { queue.removeAll(keepingCapacity: true); queueIndex = 0 }
    }

    private func finish(url: URL, id: UUID, size: Int64?, items: Int) {
        running.removeValue(forKey: id)
        if requests[url] == id {
            requests.removeValue(forKey: url)
            requesters.removeValue(forKey: url)
            progresses.removeValue(forKey: url)
            calculating.remove(url)
            if let size { cache[url] = FolderSize(bytes: size, items: items) }
        }
        drain()
    }

    public func clearCache() {
        for task in running.values { task.cancel() }
        requests.removeAll()
        requesters.removeAll()
        progresses.removeAll()
        queue.removeAll()
        queueIndex = 0
        cache.removeAll()
        calculating.removeAll()
        // Occupied slots are released only after their scans actually stop.
    }

    @concurrent private static func computeSize(of directoryURL: URL, progress: FolderSizeProgress) async -> Int64? {
        scanSize(of: directoryURL, progress: progress)
    }

    private nonisolated static func scanSize(of directoryURL: URL, progress: FolderSizeProgress) -> Int64? {
        guard !Task.isCancelled else { return nil }
        let fileManager = FileManager.default
        guard let enumerator = fileManager.enumerator(
            at: directoryURL,
            includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey, .isRegularFileKey, .isVolumeKey],
            options: [] // packages (apps, bundles) are descended so they count toward the total
        ) else {
            return nil
        }

        for case let fileURL as URL in enumerator {
            guard !Task.isCancelled else { return nil }
            do {
                let resourceValues = try fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isVolumeKey])
                // Another disk mounted inside (/Volumes/…, /System/Volumes/Data seen from /) is not this folder's size.
                if resourceValues.isVolume == true { enumerator.skipDescendants(); continue }
                let size = resourceValues.isRegularFile == true ? Int64(resourceValues.fileSize ?? 0) : 0
                progress.record(bytes: size)
            } catch {
                continue
            }
        }
        return progress.current.bytes
    }
}
