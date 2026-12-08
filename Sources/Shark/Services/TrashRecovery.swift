import Foundation

/// Where Shark moved items to the Trash, kept across launches so Put Back can work later.
/// Items Shark did not trash have no record, and Shark never guesses their original place.
public final class TrashRecordStore: @unchecked Sendable {
    public static let shared = TrashRecordStore(fileURL: TrashRecordStore.defaultFileURL)

    struct Record: Codable, Equatable {
        var original: String
        var inTrash: String
        var date: Date
        /// The item's inode when it was trashed. A different file that later takes the same Trash name has another inode.
        var inode: UInt64?
    }

    private static func inode(ofPath path: String) -> UInt64? {
        var info = stat()
        return lstat(path, &info) == 0 ? UInt64(info.st_ino) : nil
    }

    static let limit = 2000

    private let lock = NSLock()
    private var records: [Record]
    private let fileURL: URL?

    static var defaultFileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Shark/trash-records.json")
    }

    public init(fileURL: URL?) {
        self.fileURL = fileURL
        let data = fileURL.flatMap { try? Data(contentsOf: $0) }
        records = data.flatMap { try? JSONDecoder().decode([Record].self, from: $0) } ?? []
    }

    public func add(_ pairs: [(original: URL, inTrash: URL)]) {
        guard !pairs.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        let now = Date()
        for pair in pairs {
            let trashed = pair.inTrash.standardizedFileURL.path
            records.removeAll { $0.inTrash == trashed }
            records.append(Record(original: pair.original.standardizedFileURL.path, inTrash: trashed, date: now, inode: Self.inode(ofPath: trashed)))
        }
        if records.count > Self.limit { records.removeFirst(records.count - Self.limit) }
        save()
    }

    /// The original place of an item that is in the Trash now, or nil when Shark did not put it there.
    public func original(forTrashed url: URL) -> URL? {
        lock.lock(); defer { lock.unlock() }
        let path = url.standardizedFileURL.path
        guard let record = records.last(where: { $0.inTrash == path }), let current = Self.inode(ofPath: path) else { return nil }
        if let saved = record.inode, saved != current {
            // The Trash name now belongs to another item (the original was emptied or restored meanwhile).
            records.removeAll { $0.inTrash == path }
            save()
            return nil
        }
        return URL(fileURLWithPath: record.original)
    }

    public func remove(trashed urls: [URL]) {
        lock.lock(); defer { lock.unlock() }
        let paths = Set(urls.map { $0.standardizedFileURL.path })
        let before = records.count
        records.removeAll { paths.contains($0.inTrash) }
        if records.count != before { save() }
    }

    /// Drops records whose item has left the Trash. Only runs when the Trash folder can be listed,
    /// because an unreadable Trash makes every item look gone.
    public func prune(trashFolder: URL) {
        guard (try? FileManager.default.contentsOfDirectory(atPath: trashFolder.path)) != nil else { return }
        lock.lock(); defer { lock.unlock() }
        let before = records.count
        records.removeAll { !FileManager.default.fileExists(atPath: $0.inTrash) }
        if records.count != before { save() }
    }

    var count: Int { lock.lock(); defer { lock.unlock() }; return records.count }

    private func save() {
        guard let fileURL else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(records) { try? data.write(to: fileURL, options: .atomic) }
    }
}

public struct PutBackResult: Sendable {
    public var transfer = TransferResult()
    /// Items left in the Trash, each with the reason. Nothing in this list was lost.
    public var skipped: [(url: URL, reason: String)] = []
    /// Where the restored items ended up.
    public var restored: [URL] = []
}

public enum TrashLocation {
    /// `~/.Trash` in the real home folder. Under App Sandbox `homeDirectoryForCurrentUser` is the app's container,
    /// whose own `.Trash` is not the Trash, so the home folder comes from the user database.
    public static var userTrash: URL {
        URL(fileURLWithPath: realHomePath, isDirectory: true).appendingPathComponent(".Trash", isDirectory: true)
    }

    static var realHomePath: String {
        if let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir { return String(cString: dir) }
        return FileManager.default.homeDirectoryForCurrentUser.path
    }

    public static func isTrash(_ url: URL) -> Bool {
        url.standardizedFileURL.resolvingSymlinksInPath().path == userTrash.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// True for the Trash folder and everything inside it, on the home volume or another one.
    public static func contains(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.resolvingSymlinksInPath().path
        let trash = userTrash.standardizedFileURL.resolvingSymlinksInPath().path
        return path == trash || path.hasPrefix(trash + "/") || url.pathComponents.contains(".Trashes")
    }
}

extension FileOperationsService {
    /// Moves recorded Trash items back to where they came from. Name clashes go through `resolve`.
    /// Items without a record, or whose original folder is gone, stay in the Trash and are reported.
    public func putBack(items: [URL], store: TrashRecordStore = .shared,
                        resolve: @escaping CollisionHandler) async -> PutBackResult {
        var result = PutBackResult()
        result.transfer.purpose = .putBack
        for trashed in items {
            guard let original = store.original(forTrashed: trashed) else {
                result.skipped.append((trashed, L10n.text("Shark has no record of where this item came from.")))
                continue
            }
            let parent = original.deletingLastPathComponent()
            var isDir: ObjCBool = false
            guard fileManager.fileExists(atPath: parent.path, isDirectory: &isDir), isDir.boolValue else {
                result.skipped.append((trashed, L10n.format("The folder “%@” no longer exists.", L10n.literal(parent.lastPathComponent))))
                continue
            }
            // The Trash may have renamed the item ("report 2"); it goes straight back under its original name.
            let moved = await transfer(items: [trashed], to: parent, mode: .move, name: original.lastPathComponent, purpose: .putBack, resolve: resolve)
            result.transfer.actions += moved.actions
            if let error = moved.error { result.transfer.error = error }
            if moved.stopped { result.transfer.stopped = true }
            // Skipped or stopped items are still in the Trash and keep their record.
            if (try? fileManager.attributesOfItem(atPath: trashed.path)) == nil {
                result.restored.append(original)
                store.remove(trashed: [trashed])
            }
            if moved.stopped || moved.error != nil { break }
        }
        return result
    }
}

#if Sparkle
/// Finder owns the Trash and lists it over Apple Events, which needs Automation consent but not Full Disk Access.
/// Direct download only: App Review does not allow the Mac App Store build to send Apple Events to Finder.
public enum TrashFinderListing {
    static let script = """
        with timeout of 600 seconds
        tell application "Finder" to set found to URL of every item of trash
        end timeout
        set AppleScript's text item delimiters to linefeed
        return found as text
        """

    /// Finder answers with one `file://` URL per line.
    static func parse(_ output: String) -> [URL] {
        output.split(whereSeparator: \.isNewline).compactMap { URL(string: String($0)) }.filter(\.isFileURL)
    }

    /// The Trash items, or nil when Finder can't be asked (Automation denied, Finder not answering).
    /// Finder takes several seconds per call however few items are asked for, so it is asked once.
    static func itemURLs() async -> [URL]? {
        guard let urls = await run(script).map(parse) else { return nil }
        try? JSONEncoder().encode(urls.map(\.path)).write(to: cacheFile, options: .atomic)
        return urls
    }

    /// The listing Finder gave last time, still in the Trash, shown while Finder is asked again.
    static func cachedURLs() -> [URL] {
        guard let data = try? Data(contentsOf: cacheFile),
              let paths = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return paths.filter { FileManager.default.fileExists(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    private static var cacheFile: URL {
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "Shark", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("TrashListing.json")
    }

    /// osascript, not NSAppleScript, so a large Trash (about 10s for 15,000 items) doesn't hold the main thread.
    private static func run(_ source: String) async -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let running = UncheckedProcess(process)
        return await withTaskCancellationHandler {
            // ponytail: blocks one pool thread while Finder answers; move to a readability handler if that matters.
            let data = output.fileHandleForReading.readDataToEndOfFile()
            running.process.waitUntilExit()
            guard running.process.terminationStatus == 0 else { return nil }
            return String(decoding: data, as: UTF8.self)
        } onCancel: { running.process.terminate() }
    }

    private struct UncheckedProcess: @unchecked Sendable {
        let process: Process
        init(_ process: Process) { self.process = process }
    }
}

#endif

/// Empties the Trash after the user confirmed. The direct download asks Finder, which owns the Trash and also empties
/// the Trash on other volumes. The Mac App Store build may not send Apple Events to Finder (App Review guideline
/// 2.4.5), so it deletes the items in the user's Trash folder itself, which needs access to that folder.
public enum TrashEmptier {
    public enum Outcome: Sendable, Equatable {
        case done
        /// Shark may not do it: Automation to Finder was denied, or (App Store) the Trash folder can't be read.
        case notAllowed
        case failed(String)
    }

    /// Whether Empty Trash goes through Finder. Only true in the direct download.
    public static var usesFinder: Bool {
        #if Sparkle
        true
        #else
        false
        #endif
    }

    @MainActor
    public static func empty() async -> Outcome {
        #if Sparkle
        return emptyViaFinder()
        #else
        return await emptyDirectly()
        #endif
    }

    /// Deletes everything in `trash` for good, keeping the folder itself. It carries on past an item it can't delete
    /// and reports the first such item. `.notAllowed` means the folder could not be listed at all.
    static func emptyDirectly(_ trash: URL = TrashLocation.userTrash) async -> Outcome {
        await Task.detached(priority: .userInitiated) { () -> Outcome in
            let fileManager = FileManager.default
            let items: [URL]
            do {
                items = try fileManager.contentsOfDirectory(at: trash, includingPropertiesForKeys: nil)
            } catch {
                return FileSystemService.isPermissionDenied(error) ? .notAllowed : .failed(error.localizedDescription)
            }
            var failure: String?
            for item in items {
                do {
                    try fileManager.removeItem(at: item)
                } catch {
                    if failure == nil {
                        failure = L10n.format("“%@” couldn’t be deleted: %@", L10n.literal(item.lastPathComponent), error.localizedDescription)
                    }
                }
            }
            return failure.map(Outcome.failed) ?? .done
        }.value
    }

    #if Sparkle
    /// `errAEEventNotPermitted`: the user denied the Automation prompt.
    static let notPermittedCode = -1743
    /// `errAETimeout`: Finder did not answer within the Apple Event timeout, which a very large Trash can exceed.
    static let timedOutCode = -1712

    /// NSAppleScript is main-thread only, so this runs there; the call returns when Finder answers.
    @MainActor
    static func emptyViaFinder() -> Outcome {
        let failure = L10n.text("Finder did not empty the Trash.")
        guard let script = NSAppleScript(source: "tell application \"Finder\" to empty trash") else { return .failed(failure) }
        var error: NSDictionary?
        script.executeAndReturnError(&error)
        guard let error else { return .done }
        let code = error[NSAppleScript.errorNumber] as? Int
        if code == notPermittedCode { return .notAllowed }
        // Finder carries on emptying after the event times out, so this is not a failure.
        if code == timedOutCode { return .done }
        return .failed(error[NSAppleScript.errorMessage] as? String ?? failure)
    }
    #endif
}
