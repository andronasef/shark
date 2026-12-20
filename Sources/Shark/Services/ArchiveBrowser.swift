import Foundation

/// One item inside an archive. Folders an archive only implies (a zip listing "a/b.txt" with no "a/") are included.
public struct ArchiveEntry: Identifiable, Hashable, Sendable {
    /// Relative path without a trailing slash, e.g. "photos/note.txt".
    public let path: String
    public let isDirectory: Bool
    public let size: Int64
    public let modified: Date?

    public var id: String { path }
    public var name: String { (path as NSString).lastPathComponent }
    /// The folder it sits in, "" at the top.
    public var parent: String { (path as NSString).deletingLastPathComponent }
}

/// Reads, extracts from and edits archives for the archive window, with the bsdtar that ships with macOS.
public enum ArchiveBrowser {
    /// Archives Shark can open in its own window. StuffIt and friends go to Archive Utility.
    public static func canBrowse(_ url: URL) -> Bool {
        url.isFileURL && ArchiveExtractor.tarExtensions.contains(url.pathExtension.lowercased())
    }

    /// Only these can be changed: bsdtar can't write RAR, and plain tar or single-file gz are left alone.
    public static func canEdit(_ url: URL) -> Bool { ArchiveFormat.of(url) != nil }

    public static func list(_ archive: URL, password: String? = nil) async throws -> [ArchiveEntry] {
        try await withScratch(near: archive) { scratch in
            let names = scratch.appendingPathComponent("names.txt"), verbose = scratch.appendingPathComponent("verbose.txt")
            let errors = scratch.appendingPathComponent("errors.txt")
            for (flag, output) in [("-tf", names), ("-tvf", verbose)] {
                let status = try await ArchiveExtractor.run([flag, archive.path] + passphrase(password), output: output, errors: errors)
                guard status == 0 else { throw ArchiveExtractor.error(for: archive, status: status, errors: errors, password: password) }
            }
            let listing = (try? String(contentsOf: names, encoding: .utf8)) ?? ""
            if ArchiveExtractor.unsafeEntry(in: listing) != nil { throw ArchiveError.unsafePath(archive.lastPathComponent) }
            return parse(names: listing, verbose: (try? String(contentsOf: verbose, encoding: .utf8)) ?? "")
        }
    }

    /// Builds entries from `bsdtar -tf` (exact names) and `bsdtar -tvf` (sizes, dates), which list in the same order.
    static func parse(names: String, verbose: String, now: Date = Date()) -> [ArchiveEntry] {
        let nameLines = names.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        let detailLines = verbose.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        var byPath: [String: ArchiveEntry] = [:]
        var order: [String] = []
        func add(_ entry: ArchiveEntry) {
            if byPath[entry.path] == nil { order.append(entry.path) }
            // A real entry beats an implied folder; never let a later folder line turn a file into a folder.
            if let existing = byPath[entry.path], existing.modified != nil, entry.modified == nil { return }
            byPath[entry.path] = entry
        }
        for (index, raw) in nameLines.enumerated() {
            var path = raw
            while path.hasPrefix("./") { path.removeFirst(2) }
            let isDirectory = path.hasSuffix("/")
            while path.hasSuffix("/") { path.removeLast() }
            guard !path.isEmpty, path != "." else { continue }
            let detail = index < detailLines.count ? details(detailLines[index], now: now) : nil
            // Implied parent folders first, so a listing without folder entries still browses.
            var parent = (path as NSString).deletingLastPathComponent
            var parents: [String] = []
            while !parent.isEmpty { parents.insert(parent, at: 0); parent = (parent as NSString).deletingLastPathComponent }
            for folder in parents where byPath[folder] == nil {
                add(ArchiveEntry(path: folder, isDirectory: true, size: 0, modified: nil))
            }
            add(ArchiveEntry(path: path, isDirectory: isDirectory || detail?.isDirectory == true,
                             size: detail?.size ?? 0, modified: detail?.modified))
        }
        return order.compactMap { byPath[$0] }
    }

    /// "drwxr-xr-x  0 501 20  0 Dec 19 23:08 name" → kind, size, date. Nil when the line has another shape.
    private static func details(_ line: String, now: Date) -> (isDirectory: Bool, size: Int64, modified: Date?)? {
        let fields = line.split(separator: " ", omittingEmptySubsequences: true)
        guard fields.count >= 9, let size = Int64(fields[4]) else { return nil }
        let stamp = "\(fields[5]) \(fields[6]) \(fields[7])"
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        var modified: Date?
        if fields[7].contains(":") {
            // ls style: this year's dates show a time instead of the year.
            let year = Calendar.current.component(.year, from: now)
            formatter.dateFormat = "MMM d HH:mm yyyy"
            modified = formatter.date(from: "\(stamp) \(year)")
            if let date = modified, date > now.addingTimeInterval(86_400) { modified = formatter.date(from: "\(stamp) \(year - 1)") }
        } else {
            formatter.dateFormat = "MMM d yyyy"
            modified = formatter.date(from: stamp)
        }
        return (fields[0].hasPrefix("d"), size, modified)
    }

    /// The entries directly inside `folder` ("" for the top), folders first, then by name like Finder.
    public static func children(of folder: String, in entries: [ArchiveEntry]) -> [ArchiveEntry] {
        entries.filter { $0.parent == folder }.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    /// Extracts `entries` (all from one folder) into `folder` under their own names, adding " 2" on a clash.
    /// A folder comes out whole. Returns where each one landed.
    public static func extract(_ entries: [ArchiveEntry], from archive: URL, password: String? = nil, into folder: URL) async throws -> [URL] {
        guard let parent = entries.first?.parent else { return [] }
        precondition(entries.allSatisfy { $0.parent == parent }, "entries must share a folder")
        return try await withScratch(near: folder) { scratch in
            let payload = scratch.appendingPathComponent("payload", isDirectory: true)
            try FileManager.default.createDirectory(at: payload, withIntermediateDirectories: false)
            let errors = scratch.appendingPathComponent("errors.txt")
            let strip = parent.isEmpty ? [] : ["--strip-components", String(parent.split(separator: "/").count)]
            let status = try await ArchiveExtractor.run(["-xf", archive.path, "-C", payload.path] + strip + passphrase(password)
                                                        + ["--"] + entries.map { ArchiveExtractor.memberPattern($0.path) }, output: nil, errors: errors)
            guard status == 0 else { throw ArchiveExtractor.error(for: archive, status: status, errors: errors, password: password) }
            ArchiveExtractor.carryQuarantine(from: archive, to: payload)
            return try entries.map { entry in
                let source = payload.appendingPathComponent(entry.name)
                let ext = (entry.name as NSString).pathExtension
                let base = ext.isEmpty || entry.isDirectory ? entry.name : (entry.name as NSString).deletingPathExtension
                var destination = folder.appendingPathComponent(entry.name)
                var number = 2
                while FileManager.default.fileExists(atPath: destination.path) {
                    let numbered = "\(base) \(number)" + (ext.isEmpty || entry.isDirectory ? "" : ".\(ext)")
                    destination = folder.appendingPathComponent(numbered)
                    number += 1
                }
                try FileManager.default.moveItem(at: source, to: destination)
                return destination
            }
        }
    }

    /// Extracts `entries` (all in one folder) to a new private temporary folder right away, for a drag, which
    /// must hand over real files the moment it starts.
    ///
    /// `wait` blocks until bsdtar is done (it gets the process and the folder being filled) and returns false to
    /// cancel; by default it just waits. A file promise would avoid blocking, but Finder would not take ours.
    public static func extractForDrag(_ entries: [ArchiveEntry], from archive: URL, password: String? = nil,
                                      wait: (Process, URL) -> Bool = { process, _ in process.waitUntilExit(); return true }) throws -> [URL] {
        guard let parent = entries.first?.parent else { return [] }
        let fileManager = FileManager.default
        let base = tempItemsFolder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let folder = base.appendingPathComponent("items", isDirectory: true)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        var succeeded = false
        defer { if !succeeded { try? fileManager.removeItem(at: base) } }
        let errors = base.appendingPathComponent("errors.txt")
        fileManager.createFile(atPath: errors.path, contents: nil)
        let errorHandle = try FileHandle(forWritingTo: errors)
        defer { try? errorHandle.close() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/bsdtar")
        let strip = parent.isEmpty ? [] : ["--strip-components", String(parent.split(separator: "/").count)]
        process.arguments = ["-xf", archive.path, "-C", folder.path] + strip + passphrase(password)
            + ["--"] + entries.map { ArchiveExtractor.memberPattern($0.path) }
        process.environment = ProcessInfo.processInfo.environment.merging(ArchiveExtractor.bsdtarEnvironment) { _, new in new }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errorHandle
        try process.run()
        guard wait(process, folder) else {
            process.terminate()
            process.waitUntilExit()
            throw CancellationError()
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw ArchiveExtractor.error(for: archive, status: process.terminationStatus, errors: errors, password: password)
        }
        ArchiveExtractor.carryQuarantine(from: archive, to: folder)
        succeeded = true
        return entries.map { folder.appendingPathComponent($0.name) }
    }

    /// Where dragged-out and opened entries are extracted. Entries can hold decrypted contents, so leftovers
    /// older than a day are removed at launch; newer ones may still be open in another app.
    static var tempItemsFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Shark Archive Items", isDirectory: true)
    }

    public static func removeStaleTempItems(olderThan age: TimeInterval = 86_400, now: Date = Date()) {
        let fileManager = FileManager.default
        guard let folders = try? fileManager.contentsOfDirectory(at: tempItemsFolder, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        for folder in folders {
            let modified = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            if now.timeIntervalSince(modified) > age { try? fileManager.removeItem(at: folder) }
        }
    }

    /// Rewrites the archive without `removing` (paths inside it, folders with everything in them) and with
    /// `adding` (files or folders on disk) placed in `folder`. An added name that already exists there replaces it.
    /// The original is swapped for the new archive only once that is complete.
    ///
    /// ponytail: extracts everything and rebuilds, because bsdtar can't read an encrypted archive while writing
    /// one; fine for everyday archives, slow for multi-GB ones (an in-place `@archive` copy would fix that when
    /// there is no password).
    public static func rewrite(_ archive: URL, password: String? = nil, removing: [String] = [],
                               adding: [URL] = [], into folder: String = "") async throws {
        guard let format = ArchiveFormat.of(archive) else { throw ArchiveError.unsupported(archive.lastPathComponent) }
        let fileManager = FileManager.default
        try await withScratch(near: archive) { scratch in
            let tree = scratch.appendingPathComponent("tree", isDirectory: true)
            try fileManager.createDirectory(at: tree, withIntermediateDirectories: false)
            let errors = scratch.appendingPathComponent("errors.txt")
            // This disk can't keep "README" and "readme" apart: extracting would silently keep one, and the rebuilt
            // archive would lose the other. Refuse instead.
            let names = scratch.appendingPathComponent("names.txt")
            var status = try await ArchiveExtractor.run(["-tf", archive.path] + passphrase(password), output: names, errors: errors)
            guard status == 0 else { throw ArchiveExtractor.error(for: archive, status: status, errors: errors, password: password) }
            let paths = parse(names: (try? String(contentsOf: names, encoding: .utf8)) ?? "", verbose: "").map(\.path)
            if Set(paths.map { $0.lowercased() }).count != Set(paths).count {
                throw ArchiveError.failed(archive.lastPathComponent,
                                          L10n.text("It holds names that differ only in capital letters, which this Mac can't keep apart, so Shark left it unchanged."))
            }
            status = try await ArchiveExtractor.run(["-xf", archive.path, "-C", tree.path] + passphrase(password), output: nil, errors: errors)
            guard status == 0 else { throw ArchiveExtractor.error(for: archive, status: status, errors: errors, password: password) }

            let target = folder.isEmpty ? tree : tree.appendingPathComponent(folder, isDirectory: true)
            let replaced = adding.map { (folder.isEmpty ? "" : folder + "/") + $0.lastPathComponent }
            for path in Set(removing + replaced) {
                let url = tree.appendingPathComponent(path)
                // An entry name can't climb out: list() refused such archives, and this is checked again here.
                guard url.standardizedFileURL.path.hasPrefix(tree.standardizedFileURL.path + "/") else { continue }
                try? fileManager.removeItem(at: url)
            }
            if !adding.isEmpty { try fileManager.createDirectory(at: target, withIntermediateDirectories: true) }
            for url in adding { try fileManager.copyItem(at: url, to: target.appendingPathComponent(url.lastPathComponent)) }

            let topLevel = try fileManager.contentsOfDirectory(atPath: tree.path)
            let output = scratch.appendingPathComponent("new." + format.fileExtension)
            var arguments = ["-c", "-f", output.path] + format.formatArguments
            if let password, !password.isEmpty, format.supportsPassword {
                arguments += ["--options", "zip:encryption=aes256", "--passphrase", password]
            }
            arguments += ["--exclude", ".DS_Store", "-C", tree.path] + ArchiveExtractor.createOperands(topLevel)
            status = try await ArchiveExtractor.run(arguments, output: nil, errors: errors)
            guard status == 0 else { throw ArchiveExtractor.error(for: archive, status: status, errors: errors, password: password) }
            _ = try fileManager.replaceItemAt(archive, withItemAt: output)
        }
    }

    private static func passphrase(_ password: String?) -> [String] {
        // Without one bsdtar keeps asking on a terminal it doesn't have; a random one fails cleanly instead.
        ["--passphrase", password ?? UUID().uuidString]
    }

    /// A private folder on the same volume as `url`, removed afterwards.
    private static func withScratch<T>(near url: URL, _ body: (URL) async throws -> T) async throws -> T {
        let fileManager = FileManager.default
        let scratch = (try? fileManager.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                            appropriateFor: url.deletingLastPathComponent(), create: true))
            ?? fileManager.temporaryDirectory.appendingPathComponent("shark-archive-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: scratch) }
        return try await body(scratch)
    }
}
