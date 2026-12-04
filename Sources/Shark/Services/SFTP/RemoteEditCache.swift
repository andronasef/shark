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
        /// A save waits out the debounce before its upload starts.
        var saving = false
        /// The copy holds an edit the server does not have (Keep Server Copy, or an upload that could not run).
        var holdsEdit = false
        /// The Not uploaded row, shown until the edit is uploaded or discarded.
        var notUploaded: TransferOperation?
        @ObservationIgnored var watcher: FSEventsWatcher?
        @ObservationIgnored var debounce: Task<Void, Never>?
        /// The fetch running for an open; a second open of the same file waits for it rather than starting another.
        @ObservationIgnored var fetching: Task<Void, Error>?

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

    /// Edits the server does not have yet: saved and waiting, uploading, not uploaded, or kept back by Keep Server Copy.
    private(set) var pendingCount = 0

    /// Asks whether to overwrite a server copy that changed after the file was opened; true is Overwrite.
    /// A property so tests can answer without an alert.
    @ObservationIgnored var confirmConflict: @MainActor (String) async -> Bool = { name in await RemoteEditCache.askConflict(name) }
    /// Asks before an edited copy is thrown away; true is Discard.
    @ObservationIgnored var confirmDiscard: @MainActor (String) -> Bool = { name in RemoteEditCache.askDiscard(name) }
    /// Alerts of one save burst wait for each other, so they show one at a time.
    @ObservationIgnored private var lastAlert: Task<Bool, Never>?

    // MARK: Open

    /// Fetches the file's current bytes, then hands the local copy to `launch`. A copy holding an edit that
    /// has not reached the server is opened as it is: a fetch would overwrite the edit.
    func open(_ location: SFTPLocation, launch: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) }) async throws {
        let name = (location.path as NSString).lastPathComponent
        guard !name.isEmpty, name != ".", name != ".." else { throw SFTPError.invalidLocation }
        let entry = try entries[location.url.absoluteString] ?? makeEntry(location, name: name)
        if entry.uploading || entry.holdsEdit { return launch(entry.file) }
        if let fetching = entry.fetching { try await fetching.value; return launch(entry.file) }

        let fetch = Task { @MainActor in try await self.fetch(entry, title: L10n.format("Opening “%@”", L10n.literal(name))) }
        entry.fetching = fetch
        defer { entry.fetching = nil }
        try await withTaskCancellationHandler { try await fetch.value } onCancel: { fetch.cancel() }
        launch(entry.file)
    }

    private func fetch(_ entry: Entry, title: String) async throws {
        guard let server = try await serverState(of: entry.location) else {
            throw SFTPError.batchFailed(status: 1, output: "", stderr: "No such file or directory")
        }
        // The fetch lands beside the copy and replaces it only once whole, so a failed one costs nothing.
        let staging = entry.folder.appendingPathComponent(".fetching")
        try? FileManager.default.removeItem(at: staging)
        let before = Self.localState(entry.file)
        try await SFTPTransfers.shared.fulfilPromise(entry.location, isDirectory: false, to: staging, title: title)
        // A save not yet uploaded, or made while the fetch ran, is newer than the fetched bytes: it stays, and
        // uploads as any save (it may already have).
        if let local = Self.localState(entry.file), local != before || local != entry.synced {
            try? FileManager.default.removeItem(at: staging)
            return
        }
        try? FileManager.default.removeItem(at: entry.file)
        try FileManager.default.moveItem(at: staging, to: entry.file)

        entry.baseline = server
        entry.synced = Self.localState(entry.file) ?? server
        watch(entry)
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

    /// A fresh `<session root>/preview/<UUID>` folder (0700) for one Quick Look run; `clear()` removes it with the rest.
    func previewFolder() throws -> URL {
        let parent = try sessionRoot().appendingPathComponent("preview")
        let folder = parent.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        return folder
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
        entry.saving = true
        updatePending()
        entry.debounce = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            entry.saving = false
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
        // A retry replaces the Not uploaded row.
        if let old = entry.notUploaded { transfers.drop(old); entry.notUploaded = nil }
        let title = L10n.format("Uploading “%@” to %@", L10n.literal(entry.name), entry.location.server.displayName)
        let row = TransferOperation(control: TransferControl(title: title), kind: .upload)
        row.serverKey = SFTPTransfers.key(for: entry.location.server)
        transfers.adopt(row)
        do {
            // The server's copy may have moved on since this one was opened (T-23-32).
            let item = try await serverItem(of: entry.location)
            let current = item.map(Self.state)
            if EditConflict.isConflict(recorded: entry.baseline, current: current), !(await overwritesServer(entry.name)) {
                // Keep Server Copy: nothing is sent and the baseline stays, so the next save asks again. Quit still warns.
                row.finish()
                transfers.drop(row)
                entry.synced = now
                entry.holdsEdit = true
                return
            }
            // The server copy is replaced in one step, so a failed or stopped upload leaves it whole and a retry
            // finds no change to call a conflict. A link is written through instead, so it stays a link.
            let throughLink = item?.isSymlink == true
            let work = Task { @MainActor in
                if throughLink { try await SFTPService.shared.upload(entry.file, to: entry.location) }
                else { try await SFTPService.shared.replaceFile(entry.location, with: entry.file) }
            }
            row.onCancel = { work.cancel() }
            try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
            row.finish()
            transfers.drop(row)
            entry.synced = now
            entry.holdsEdit = false
            entry.baseline = (try? await serverState(of: entry.location)) ?? now
            transfers.post(notice: L10n.format("Uploaded “%@”", L10n.literal(entry.name)), seconds: 3)
        } catch {
            row.finish()
            row.phase = .notUploaded(RemoteFailure.transferReason(error))
            row.onCancel = nil
            row.retry = { [weak self] in Task { await self?.sync(entry) } }
            row.showCopy = { NSWorkspace.shared.activateFileViewerSelecting([entry.file]) }
            row.discard = { [weak self] in self?.discard(entry) }
            entry.holdsEdit = true
            entry.notUploaded = row
        }
    }

    private func updatePending() {
        pendingCount = entries.values.filter { $0.saving || $0.uploading || $0.notUploaded != nil || $0.holdsEdit }.count
    }

    /// Tries every Not uploaded edit on `server` again, conflict check included. Called once the server is reachable.
    func retryPending(for server: SFTPServer) {
        for entry in entries.values where entry.notUploaded != nil && entry.location.server == server {
            Task { await sync(entry) }
        }
    }

    /// Throws the edited copy away after asking; the server file is never touched.
    private func discard(_ entry: Entry) {
        guard confirmDiscard(entry.name) else { return }
        entry.debounce?.cancel()
        entry.watcher?.stop()
        if let row = entry.notUploaded { SFTPTransfers.shared.drop(row) }
        try? FileManager.default.removeItem(at: entry.folder)
        entries[entry.key] = nil
        updatePending()
    }

    // MARK: Alerts

    private func overwritesServer(_ name: String) async -> Bool {
        let previous = lastAlert
        let answer = Task { @MainActor in
            _ = await previous?.value
            return await confirmConflict(name)
        }
        lastAlert = answer
        return await answer.value
    }

    private static func askConflict(_ name: String) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.format("“%@” changed on the server", L10n.literal(name))
        alert.informativeText = L10n.text("It was changed on the server after you opened it. Overwrite it with your version, or keep the server’s copy? Your version stays on this Mac until you quit.")
        // The safe choice comes first, so it is the default.
        alert.addButton(withTitle: L10n.text("Keep Server Copy"))
        alert.addButton(withTitle: L10n.text("Overwrite")).hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn
    }

    private static func askDiscard(_ name: String) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.format("Discard your changes to “%@”?", L10n.literal(name))
        alert.informativeText = L10n.text("The edited copy on this Mac will be deleted. The file on the server stays as it is.")
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.addButton(withTitle: L10n.text("Discard")).hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn
    }

    // MARK: Servers and the Mac

    /// The file as the server lists it now, or nil when it is not there. A server that cannot be reached throws.
    private func serverState(of location: SFTPLocation) async throws -> EditBaseline? {
        try await serverItem(of: location).map(Self.state)
    }

    private func serverItem(of location: SFTPLocation) async throws -> FileItem? {
        guard let parent = location.parent else { throw SFTPError.invalidLocation }
        let name = (location.path as NSString).lastPathComponent
        return try await SFTPService.shared.list(parent.url, showHidden: true).first { $0.name == name }
    }

    private static func state(_ item: FileItem) -> EditBaseline { EditBaseline(modified: item.dateModified, size: item.fileSize) }

    private static func localState(_ url: URL) -> EditBaseline? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let modified = attributes[.modificationDate] as? Date,
              let size = attributes[.size] as? NSNumber else { return nil }
        return EditBaseline(modified: modified, size: size.int64Value)
    }

    // MARK: Quitting

    /// What the quit alert says while `pending` edits have not reached the server, or else while `transfers` jobs
    /// are running or waiting; nil when there is nothing to warn about. An edit's own upload is one of the jobs,
    /// so edits come first and are not counted twice.
    static func quitPrompt(pending: Int, transfers: Int = 0) -> (title: String, body: String)? {
        guard pending > 0 else {
            guard transfers > 0 else { return nil }
            return (L10n.text("Quit while transfers are running?"),
                    L10n.format("%d transfers haven’t finished. If you quit now, they stop before they’re done.", transfers))
        }
        let body = pending == 1
            ? L10n.text("1 file you edited hasn’t been uploaded to the server. If you quit now, the change is lost.")
            : L10n.format("%d files you edited haven’t been uploaded to the server. If you quit now, the changes are lost.", pending)
        return (L10n.text("Quit with unsent changes?"), body)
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
