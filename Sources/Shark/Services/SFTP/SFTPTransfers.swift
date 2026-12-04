#if Sparkle
import Foundation
import Observation

/// A failure whose words are already fit for the user: `RemoteFailure.transferReason` passes it through.
struct RemoteTransferError: LocalizedError, Equatable {
    let reason: String
    var errorDescription: String? { reason }
}

/// At most `limit` jobs run per server; the rest wait their turn, first come first served.
@MainActor
final class SFTPTransferLimiter {
    let limit: Int
    private var running: [String: Int] = [:]
    private var waiting: [String: [(id: UUID, continuation: CheckedContinuation<Void, Error>)]] = [:]

    init(limit: Int = 2) { self.limit = limit }

    /// Returns when a slot is free; throws `CancellationError` if the task is cancelled while it waits.
    func acquire(_ key: String) async throws {
        try Task.checkCancellation()
        if running[key, default: 0] < limit {
            running[key, default: 0] += 1
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waiting[key, default: []].append((id, continuation))
            }
        } onCancel: {
            Task { @MainActor in self.cancelWaiter(id, key: key) }
        }
    }

    /// The slot passes straight to the longest waiter, so the count stays put.
    func release(_ key: String) {
        if var queue = waiting[key], !queue.isEmpty {
            let next = queue.removeFirst()
            waiting[key] = queue
            next.continuation.resume()
        } else {
            running[key, default: 1] -= 1
        }
    }

    private func cancelWaiter(_ id: UUID, key: String) {
        guard let index = waiting[key]?.firstIndex(where: { $0.id == id }) else { return }
        let waiter = waiting[key]!.remove(at: index)
        waiter.continuation.resume(throwing: CancellationError())
    }
}

/// Moves files between this Mac and servers for paste and drop: the rows shown in Transfers, and the work behind them.
@MainActor
@Observable
final class SFTPTransfers {
    static let shared = SFTPTransfers()

    /// Rows for remote transfers, shown next to the pane's own copies.
    private(set) var operations: [TransferOperation] = []
    @ObservationIgnored let limiter = SFTPTransferLimiter()

    /// What a job does, worked out once from where its items come from and go to.
    private struct Plan {
        let urls: [URL]
        let directory: URL
        let mode: TransferMode
        let kind: TransferOperation.Kind
        /// The server whose limit applies and whose name titles the row.
        let server: SFTPServer

        var limiterKey: String { "\(server.destination):\(server.effectivePort)" }

        init?(urls: [URL], directory: URL, mode: TransferMode) {
            guard let first = urls.first else { return nil }
            let from = SFTPLocation(url: first)?.server
            let to = SFTPLocation(url: directory)?.server
            self.urls = urls
            self.directory = directory
            self.mode = mode
            switch (from, to) {
            case (nil, let to?) where urls.allSatisfy(\.isFileURL):
                kind = .upload
                server = to
            case (let from?, nil) where urls.allSatisfy({ SFTPLocation(url: $0)?.server == from }):
                kind = .download
                server = from
            case (let from?, let to?) where urls.allSatisfy({ SFTPLocation(url: $0)?.server == from }):
                kind = from == to && mode == .move ? .move : .download
                server = from
            default:
                return nil
            }
        }

        var title: String {
            let name = L10n.literal(urls[0].lastPathComponent)
            let host = server.displayName
            switch (kind, urls.count == 1) {
            case (.upload, true): return L10n.format("Uploading “%@” to %@", name, host)
            case (.upload, false): return L10n.format("Uploading %d items to %@", urls.count, host)
            case (.move, true): return L10n.format("Moving “%@” to %@", name, host)
            case (.move, false): return L10n.format("Moving %d items to %@", urls.count, host)
            case (_, true): return L10n.format("Downloading “%@” from %@", name, host)
            case (_, false): return L10n.format("Downloading %d items from %@", urls.count, host)
            }
        }
    }

    /// The state of one run, shared by every item it places.
    private final class Run {
        let mode: TransferMode
        let control: TransferControl
        let resolve: CollisionHandler
        var stopped = false
        /// Items copied across, to be removed from their source once the whole run has succeeded (a move).
        var copied: [FileItem] = []
        /// Fresh listings of server folders, read once per folder per run.
        var listings: [SFTPLocation: [String: FileItem]] = [:]

        init(mode: TransferMode, control: TransferControl, resolve: @escaping CollisionHandler) {
            self.mode = mode
            self.control = control
            self.resolve = resolve
        }
    }

    /// Pastes `urls` into `directory`: Mac items upload, server items download, and items on a server move
    /// or copy inside it. `refresh` reloads the pane after a Retry, which no caller is awaiting.
    func run(_ urls: [URL], to directory: URL, mode: TransferMode, resolve: @escaping CollisionHandler,
             refresh: (@MainActor () async -> Void)? = nil) async -> TransferResult {
        var result = TransferResult()
        guard let plan = Plan(urls: urls, directory: directory, mode: mode) else {
            result.error = SFTPError.invalidLocation
            return result
        }
        let operation = TransferOperation(control: TransferControl(title: plan.title), kind: plan.kind)
        operation.phase = .queued
        operations.append(operation)

        let work = Task { @MainActor () -> TransferResult in
            var result = TransferResult()
            do {
                try await limiter.acquire(plan.limiterKey)
                defer { limiter.release(plan.limiterKey) }
                operation.phase = .running
                result = try await execute(plan, operation: operation, resolve: resolve)
            } catch is CancellationError {
                result.stopped = true
            } catch {
                result.error = error
            }
            return result
        }
        operation.onCancel = { work.cancel() }
        result = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        operation.finish()
        operation.onCancel = nil

        if let error = result.error {
            let reason = RemoteFailure.transferReason(error)
            result.error = RemoteTransferError(reason: reason)
            operation.phase = .failed(reason)
            operation.retry = { [weak self] in
                guard let self else { return }
                self.operations.removeAll { $0.id == operation.id }
                Task { @MainActor in
                    _ = await self.run(urls, to: directory, mode: mode, resolve: resolve, refresh: refresh)
                    await refresh?()
                }
            }
            operation.onDismiss = { [weak self] in self?.operations.removeAll { $0.id == operation.id } }
        } else {
            remove(operation, after: result.stopped ? 0 : 1.5)
        }
        return result
    }

    private func remove(_ operation: TransferOperation, after seconds: Double) {
        guard seconds > 0 else { return operations.removeAll { $0.id == operation.id } }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            self?.operations.removeAll { $0.id == operation.id }
        }
    }

    // MARK: The job

    private func execute(_ plan: Plan, operation: TransferOperation, resolve: @escaping CollisionHandler) async throws -> TransferResult {
        var directory = plan.directory
        if var location = SFTPLocation(url: directory), location.isHome {
            location.path = try await SFTPService.shared.homePath(location.server)
            directory = location.url
        }
        let sources = try await resolveSources(plan.urls)
        // A download's bar is determinate only when every size is known from the listing: a folder's is not.
        if plan.kind == .download, !sources.contains(where: \.isDirectory) {
            operation.control.addTotal(sources.reduce(0) { $0 + $1.fileSize })
        }
        let run = Run(mode: plan.mode, control: operation.control, resolve: resolve)
        for item in sources where !run.stopped { try await place(item, into: directory, run: run) }
        try await removeMovedSources(run)
        var result = TransferResult()
        result.stopped = run.stopped
        return result
    }

    /// Mac items as they are, server items as the server lists them now (a folder tells apart from a file only that way).
    private func resolveSources(_ urls: [URL]) async throws -> [FileItem] {
        var listings: [SFTPLocation: [String: FileItem]] = [:]
        var items: [FileItem] = []
        for url in urls {
            guard let location = SFTPLocation(url: url) else {
                items.append(.describing(url.standardizedFileURL))
                continue
            }
            guard let parent = location.parent else { throw SFTPError.invalidLocation }
            if listings[parent] == nil {
                let listed = try await SFTPService.shared.list(parent.url, showHidden: true)
                listings[parent] = Dictionary(listed.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
            }
            let name = (location.path as NSString).lastPathComponent
            guard let item = listings[parent]?[name] else {
                throw SFTPError.batchFailed(status: 1, output: "", stderr: "No such file or directory")
            }
            items.append(item)
        }
        return items
    }

    // MARK: Placing

    private func place(_ item: FileItem, into directory: URL, run: Run) async throws {
        let target = Self.child(directory, item.name)
        if Self.parent(of: item.url) == Self.key(directory) {
            // Already here: a move does nothing.
            if run.mode == .move { return }
            throw SFTPError.invalidLocation
        }
        if Self.isSelfOrDescendant(directory, of: item.url) { throw FileOperationError.intoItself(item.name) }
        if try await existingItem(item.name, in: directory, run: run) != nil {
            throw FileOperationError.alreadyExists(item.name)
        }
        try await transferOne(item, to: target, run: run)
        if let location = SFTPLocation(url: directory) { run.listings[location]?[item.name] = item }
    }

    /// What already sits under `name` in `directory`, read now. The Mac is asked directly; a server folder is
    /// listed once per run.
    private func existingItem(_ name: String, in directory: URL, run: Run) async throws -> FileItem? {
        guard let location = SFTPLocation(url: directory) else {
            let url = directory.appendingPathComponent(name)
            return (try? FileManager.default.attributesOfItem(atPath: url.path)) == nil ? nil : .describing(url)
        }
        if run.listings[location] == nil {
            let listed = try await SFTPService.shared.list(location.url, showHidden: true)
            run.listings[location] = Dictionary(listed.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        }
        return run.listings[location]?[name]
    }

    /// Copies one item to `target`, a path that does not exist yet (sftp would otherwise put it inside).
    private func transferOne(_ item: FileItem, to target: URL, run: Run) async throws {
        switch (SFTPLocation(url: item.url), SFTPLocation(url: target)) {
        case (nil, let to?):
            do {
                try await SFTPService.shared.upload(item.url, to: to)
            } catch {
                // A stopped single-file upload leaves a half-written file; a folder is left for the user to judge.
                if error is CancellationError, !item.isDirectory {
                    await Task.detached { try? await SFTPService.shared.remove(to, isDirectory: false) }.value
                }
                throw error
            }
        case (let from?, nil):
            try await download(from, to: target, run: run)
        case (let from?, let to?):
            if from.server == to.server, run.mode == .move {
                try await SFTPService.shared.rename(from, to: to)
                return
            }
            try await relay(from, to: to, run: run)
        default:
            throw SFTPError.invalidLocation
        }
        run.copied.append(item)
    }

    /// Download with a bar: the destination grows while sftp runs, so its size is the progress (RESEARCH A4).
    private func download(_ remote: SFTPLocation, to local: URL, run: Run) async throws {
        let control = run.control
        let before = control.snapshot.done
        let poller = Task.detached {
            var last: Int64 = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(400))
                let size = FileCopier.totalSize(of: [local])
                if size > last { control.addDone(size - last); last = size }
            }
        }
        defer { poller.cancel() }
        do {
            try await SFTPService.shared.download(remote, to: local)
        } catch {
            // The target did not exist before this job, so whatever is there is its leftover.
            try? FileManager.default.removeItem(at: local)
            throw error
        }
        poller.cancel()
        await poller.value
        let wanted = before + FileCopier.totalSize(of: [local])
        if control.snapshot.done < wanted { control.addDone(wanted - control.snapshot.done) }
    }

    /// Server to server through a temporary folder on this Mac: down, then up. The folder is always removed.
    private func relay(_ from: SFTPLocation, to: SFTPLocation, run: Run) async throws {
        let folder = try await SFTPService.shared.makeRelayDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let staged = folder.appendingPathComponent("item")
        try await download(from, to: staged, run: run)
        try await SFTPService.shared.upload(staged, to: to)
    }

    /// A move leaves nothing behind: sources copied across go to the Trash (the Mac) or are deleted (a server).
    private func removeMovedSources(_ run: Run) async throws {
        guard run.mode == .move else { return }
        for item in run.copied {
            if let location = SFTPLocation(url: item.url) {
                try await SFTPService.shared.remove(location, isDirectory: item.isDirectory && !item.isSymlink)
            } else {
                try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
            }
        }
    }

    // MARK: Paths

    /// `name` inside `directory`, on the Mac or on a server.
    static func child(_ directory: URL, _ name: String) -> URL {
        SFTPLocation(url: directory)?.appending(name).url ?? directory.appendingPathComponent(name)
    }

    /// A comparable form of a folder: a server location or a standardized Mac path.
    private static func key(_ url: URL) -> String {
        SFTPLocation(url: url).map { "\($0.server.destination):\($0.server.effectivePort)\($0.path)" } ?? url.standardizedFileURL.path
    }

    private static func parent(of url: URL) -> String {
        if let location = SFTPLocation(url: url), let parent = location.parent { return key(parent.url) }
        return key(url.deletingLastPathComponent())
    }

    /// `directory` is `item` itself or lies inside it (only possible on one server).
    private static func isSelfOrDescendant(_ directory: URL, of item: URL) -> Bool {
        guard let dir = SFTPLocation(url: directory), let source = SFTPLocation(url: item), dir.server == source.server else { return false }
        return dir.path == source.path || dir.path.hasPrefix(source.path == "/" ? "/" : source.path + "/")
    }
}
#endif
