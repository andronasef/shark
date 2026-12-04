#if Sparkle
import AppKit
import Foundation
import Observation

/// What a file looked like at one moment: when it was modified and how big it was.
struct EditBaseline: Equatable {
    var modified: Date
    var size: Int64
}

/// Whether the server's copy moved on since the one the user opened.
enum EditConflict {
    /// A different modified time at minute resolution (all `ls` tells), or a different size. A file that is gone counts.
    static func isConflict(recorded: EditBaseline, current: EditBaseline?) -> Bool {
        guard let current else { return true }
        return minute(recorded.modified) != minute(current.modified) || recorded.size != current.size
    }

    private static func minute(_ date: Date) -> Int { Int((date.timeIntervalSince1970 / 60).rounded(.down)) }
}

/// Remote files opened in their own app. Each open fetches a fresh copy into a private per-session folder,
/// watches it, and uploads every save back.
@MainActor
@Observable
final class RemoteEditCache {
    static let shared = RemoteEditCache()

    /// One remote file and its copy on this Mac.
    @MainActor
    private final class Entry {
        let key: String
        let location: SFTPLocation
        let name: String
        let folder: URL
        let file: URL
        /// What the server had when the copy was fetched or last uploaded.
        var baseline: EditBaseline
        /// What the copy looked like when it last matched the server; a change event that finds the same is not a save.
        var synced: EditBaseline
        var uploading = false
        var queued = false
        @ObservationIgnored var watcher: FSEventsWatcher?
        @ObservationIgnored var debounce: Task<Void, Never>?

        init(location: SFTPLocation, name: String, folder: URL) {
            key = location.url.absoluteString
            self.location = location
            self.name = name
            self.folder = folder
            file = folder.appendingPathComponent(name)
            baseline = EditBaseline(modified: .distantPast, size: 0)
            synced = baseline
        }
    }

    @ObservationIgnored private var entries: [String: Entry] = [:]
    @ObservationIgnored private var rootURL: URL?

    /// Edits whose upload is running or could not run.
    private(set) var pendingCount = 0

    // MARK: Open

    /// Fetches the file's current bytes, then hands the local copy to `launch`. A copy holding an edit that
    /// has not reached the server is opened as it is: a fetch would overwrite the edit.
    func open(_ location: SFTPLocation, launch: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) }) async throws {
        let name = (location.path as NSString).lastPathComponent
        guard !name.isEmpty, name != ".", name != ".." else { throw SFTPError.invalidLocation }
        let entry = try entries[location.url.absoluteString] ?? makeEntry(location, name: name)
        if entry.uploading { return launch(entry.file) }

        guard let server = try await serverState(of: location) else {
            throw SFTPError.batchFailed(status: 1, output: "", stderr: "No such file or directory")
        }
        // The fetch lands beside the copy and replaces it only once whole, so a failed one costs nothing.
        let staging = entry.folder.appendingPathComponent(".fetching")
        try? FileManager.default.removeItem(at: staging)
        let title = L10n.format("Opening “%@”", L10n.literal(name))
        try await SFTPTransfers.shared.fulfilPromise(location, isDirectory: false, to: staging, title: title)
        try? FileManager.default.removeItem(at: entry.file)
        try FileManager.default.moveItem(at: staging, to: entry.file)

        entry.baseline = server
        entry.synced = Self.localState(entry.file) ?? server
        watch(entry)
        launch(entry.file)
    }

    private func makeEntry(_ location: SFTPLocation, name: String) throws -> Entry {
        let folder = try sessionRoot().appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        let entry = Entry(location: location, name: name, folder: folder)
        entries[entry.key] = entry
        return entry
    }

    /// `Shark-Edit-<UUID>` under the per-user temporary folder, readable by this user alone (T-23-31).
    private func sessionRoot() throws -> URL {
        if let rootURL { return rootURL }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Shark-Edit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        rootURL = root
        return root
    }

    // MARK: Saves

    private func watch(_ entry: Entry) {
        let watcher = entry.watcher ?? FSEventsWatcher()
        entry.watcher = watcher
        let key = entry.key
        watcher.watch(url: entry.folder) { [weak self] in
            Task { @MainActor in
                if let self, let entry = self.entries[key] { self.changed(entry) }
            }
        }
    }

    /// Editors save in bursts (a temp file, a rename, a touch), so one upload follows 400 ms of quiet (T-23-34).
    private func changed(_ entry: Entry) {
        entry.debounce?.cancel()
        entry.debounce = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await self?.sync(entry)
        }
    }

    /// At most one upload per file; a save during one queues a single follow-up.
    private func sync(_ entry: Entry) async {
        if entry.uploading { entry.queued = true; return }
        entry.uploading = true
        updatePending()
        repeat {
            entry.queued = false
            await uploadOnce(entry)
        } while entry.queued
        entry.uploading = false
        updatePending()
    }

    private func uploadOnce(_ entry: Entry) async {
        guard let now = Self.localState(entry.file), now != entry.synced else { return }
        let transfers = SFTPTransfers.shared
        let title = L10n.format("Uploading “%@” to %@", L10n.literal(entry.name), entry.location.server.displayName)
        let row = TransferOperation(control: TransferControl(title: title), kind: .upload)
        transfers.adopt(row)
        let work = Task { @MainActor in try await SFTPService.shared.upload(entry.file, to: entry.location) }
        row.onCancel = { work.cancel() }
        do {
            try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
            row.finish()
            transfers.drop(row)
            entry.synced = now
            entry.baseline = (try? await serverState(of: entry.location)) ?? now
            transfers.post(notice: L10n.format("Uploaded “%@”", L10n.literal(entry.name)), seconds: 3)
        } catch {
            row.finish()
            row.phase = .failed(RemoteFailure.transferReason(error))
            row.onDismiss = { transfers.drop(row) }
        }
    }

    private func updatePending() {
        pendingCount = entries.values.filter(\.uploading).count
    }

    // MARK: Servers and the Mac

    /// The file as the server lists it now, or nil when it is not there. A server that cannot be reached throws.
    private func serverState(of location: SFTPLocation) async throws -> EditBaseline? {
        guard let parent = location.parent else { throw SFTPError.invalidLocation }
        let name = (location.path as NSString).lastPathComponent
        let item = try await SFTPService.shared.list(parent.url, showHidden: true).first { $0.name == name }
        return item.map { EditBaseline(modified: $0.dateModified, size: $0.fileSize) }
    }

    private static func localState(_ url: URL) -> EditBaseline? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let modified = attributes[.modificationDate] as? Date,
              let size = attributes[.size] as? NSNumber else { return nil }
        return EditBaseline(modified: modified, size: size.int64Value)
    }

    // MARK: Clearing

    /// Stops every watcher and removes the session folder with every copy in it.
    func clear() {
        for entry in entries.values {
            entry.debounce?.cancel()
            entry.watcher?.stop()
        }
        entries.removeAll()
        if let rootURL { try? FileManager.default.removeItem(at: rootURL) }
        rootURL = nil
        pendingCount = 0
    }
}
#endif
