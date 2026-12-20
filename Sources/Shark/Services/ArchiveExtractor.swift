import Foundation
import os

public enum ArchiveError: LocalizedError, Equatable {
    case unsafePath(String)
    case empty(String)
    case unsupported(String)
    case failed(String, String)
    /// The archive holds encrypted items and no password was given.
    case needsPassword(String)
    case wrongPassword(String)

    public var errorDescription: String? {
        switch self {
        case .unsafePath(let archive):
            return L10n.format("“%@” was not extracted because it contains items that would be written outside its folder.", L10n.literal(archive))
        case .empty(let archive):
            return L10n.format("“%@” is empty.", L10n.literal(archive))
        case .unsupported(let archive):
            return L10n.format("Shark can’t read “%@”.", L10n.literal(archive))
        case .failed(let archive, let reason):
            return L10n.format("“%@” couldn’t be extracted: %@", L10n.literal(archive), L10n.literal(reason))
        case .needsPassword(let archive):
            return L10n.format("“%@” is protected with a password.", L10n.literal(archive))
        case .wrongPassword(let archive):
            return L10n.format("That password doesn’t open “%@”.", L10n.literal(archive))
        }
    }

    /// Archive Utility reads more formats and asks for passwords, so it is the fallback for these.
    public var offersArchiveUtility: Bool {
        switch self {
        case .unsupported: return true
        case .failed(_, let reason): return reason.localizedCaseInsensitiveContains("encrypt") || reason.localizedCaseInsensitiveContains("passphrase")
        default: return false
        }
    }
}

/// Unpacks archives next to themselves using the `bsdtar` that ships with macOS.
///
/// Everything is extracted into a private staging folder first. The archive's entry names are
/// checked before anything is written, so absolute and `..` paths never reach the disk, and
/// bsdtar itself refuses to write through a symbolic link. Only then is the result moved beside
/// the archive, through the same conflict choices as paste. Staging is always removed.
public enum ArchiveExtractor {
    static let tarExtensions: Set<String> = ["zip", "tar", "tgz", "tbz", "tbz2", "txz", "7z", "rar", "cpio", "gz", "bz2", "xz", "lzma"]
    static let archiveUtilityExtensions: Set<String> = ["sit", "sitx", "zipx"]
    private static let compoundSuffixes = [".tar.gz", ".tar.bz2", ".tar.xz", ".tar.lzma", ".tar.z"]

    public static func isArchive(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return tarExtensions.contains(ext) || archiveUtilityExtensions.contains(ext)
    }

    /// The folder name for an archive with several top-level items: "photos.tar.gz" → "photos".
    public static func baseName(of url: URL) -> String {
        let name = url.lastPathComponent
        let lower = name.lowercased()
        if let suffix = compoundSuffixes.first(where: { lower.hasSuffix($0) }) { return String(name.dropLast(suffix.count)) }
        return url.deletingPathExtension().lastPathComponent
    }

    /// Entry names that would leave the extraction folder.
    static func unsafeEntry(in listing: String) -> String? {
        for line in listing.split(separator: "\n", omittingEmptySubsequences: true) {
            let path = String(line)
            if path.hasPrefix("/") || path.split(separator: "/").contains("..") { return path }
        }
        return nil
    }

    /// Extracts `archive` beside itself: one top-level item as it is, several in a folder named after
    /// the archive, or always that folder with `intoFolder`. The result's actions are ready for one undo step.
    /// Encrypted items throw `.needsPassword` (no `password`) or `.wrongPassword`.
    public static func extract(_ archive: URL, password: String? = nil, intoFolder: Bool = false,
                               resolve: @escaping CollisionHandler) async throws -> TransferResult {
        let fileManager = FileManager.default
        let directory = archive.deletingLastPathComponent()
        let name = archive.lastPathComponent
        if archiveUtilityExtensions.contains(archive.pathExtension.lowercased()) { throw ArchiveError.unsupported(name) }

        // The system's per-volume scratch folder: same volume as the archive (the final move is a rename),
        // swept by the system if Shark dies, and nothing hidden appears beside the archive meanwhile.
        let staging: URL
        do {
            staging = try fileManager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: directory, create: true)
        } catch {
            staging = directory.appendingPathComponent(".shark-extract-\(UUID().uuidString)", isDirectory: true)
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: false)
        }
        defer { try? fileManager.removeItem(at: staging) }

        let listing = staging.appendingPathComponent("listing.txt")
        let errors = staging.appendingPathComponent("errors.txt")
        func failure(_ status: Int32) -> ArchiveError { error(for: archive, status: status, errors: errors, password: password) }

        // Always pass a passphrase: without one bsdtar keeps asking on a terminal it doesn't have. A random
        // one opens nothing and turns encrypted items into a clean "Incorrect passphrase" error.
        let passphrase = ["--passphrase", password ?? UUID().uuidString]
        let listStatus = try await run(["-tf", archive.path] + passphrase, output: listing, errors: errors)
        guard listStatus == 0 else { throw failure(listStatus) }
        let names = (try? String(contentsOf: listing, encoding: .utf8)) ?? ""
        if unsafeEntry(in: names) != nil { throw ArchiveError.unsafePath(name) }

        let payload = staging.appendingPathComponent("payload", isDirectory: true)
        try fileManager.createDirectory(at: payload, withIntermediateDirectories: false)
        let status = try await run(["-xf", archive.path, "-C", payload.path] + passphrase, output: nil, errors: errors)
        // bsdtar exits 1 when it cannot apply a Mac metadata entry (__MACOSX/._name) although every file
        // was written. That alone is not a failed extraction.
        let warnings = ((try? String(contentsOf: errors, encoding: .utf8)) ?? "").split(separator: "\n")
            .filter { !$0.contains("Error exit delayed") }  // bsdtar's own summary line
        let onlyMetadataWarnings = !warnings.isEmpty && warnings.allSatisfy { $0.localizedCaseInsensitiveContains("restore metadata") }
        guard status == 0 || onlyMetadataWarnings else { throw failure(status) }
        try Task.checkCancellation()

        // Archive Utility ignores these zip leftovers, and so do we.
        for junk in ["__MACOSX", ".DS_Store"] { try? fileManager.removeItem(at: payload.appendingPathComponent(junk)) }
        let children = try fileManager.contentsOfDirectory(at: payload, includingPropertiesForKeys: nil, options: [])
        guard !children.isEmpty else { throw ArchiveError.empty(name) }
        // bsdtar drops the Gatekeeper flag a download carries; Archive Utility keeps it. Re-apply it
        // before anything leaves staging.
        carryQuarantine(from: archive, to: payload)
        let item: URL
        if children.count == 1 && !intoFolder {
            item = children[0]
        } else {
            // Its own folder, so a name like "payload" or "errors.txt" can't collide with the scratch files.
            let results = staging.appendingPathComponent("results", isDirectory: true)
            try fileManager.createDirectory(at: results, withIntermediateDirectories: false)
            let base = baseName(of: archive)
            item = results.appendingPathComponent(base.isEmpty ? name.trimmingCharacters(in: CharacterSet(charactersIn: ".")) : base, isDirectory: true)
            try fileManager.moveItem(at: payload, to: item)
        }

        var result = await FileOperationsService.shared.transfer(items: [item], to: directory, mode: .move, purpose: .extract, resolve: resolve)
        // The moves came out of staging, so undo means "remove what was extracted", not "move back".
        result.actions = result.actions.compactMap { action in
            switch action {
            case .move(let pairs): return .create(urls: pairs.map(\.destination), name: L10n.text("Extract"))
            default: return action
            }
        }
        return result
    }

    /// What a failed bsdtar run on `archive` means, from its error output.
    static func error(for archive: URL, status: Int32, errors: URL, password: String?) -> ArchiveError {
        let name = archive.lastPathComponent
        let text = (try? String(contentsOf: errors, encoding: .utf8)) ?? ""
        let reason = text.split(separator: "\n").first.map(String.init) ?? ""
        if reason.localizedCaseInsensitiveContains("Unrecognized archive format") { return .unsupported(name) }
        if text.localizedCaseInsensitiveContains("passphrase") { return password == nil ? .needsPassword(name) : .wrongPassword(name) }
        return .failed(name, reason.isEmpty ? L10n.format("tar failed with status %d", status) : reason)
    }

    private static let quarantineKey = "com.apple.quarantine"

    /// Copies the archive's quarantine attribute onto everything extracted from it (links themselves, not their targets).
    static func carryQuarantine(from archive: URL, to payload: URL) {
        let size = getxattr(archive.path, quarantineKey, nil, 0, 0, 0)
        guard size > 0 else { return }
        var value = [UInt8](repeating: 0, count: size)
        guard getxattr(archive.path, quarantineKey, &value, size, 0, 0) == size else { return }
        func flag(_ url: URL) { _ = setxattr(url.path, quarantineKey, value, size, 0, XATTR_NOFOLLOW) }
        guard let entries = FileManager.default.enumerator(at: payload, includingPropertiesForKeys: nil) else { return }
        for case let url as URL in entries { flag(url) }
    }

    /// One bsdtar run. Output goes to files so a large listing can never fill a pipe and stall it.
    static func run(_ arguments: [String], output: URL?, errors: URL) async throws -> Int32 {
        try Task.checkCancellation()
        let fileManager = FileManager.default
        func handle(_ url: URL?) throws -> FileHandle? {
            guard let url else { return nil }
            if !fileManager.fileExists(atPath: url.path) { fileManager.createFile(atPath: url.path, contents: nil) }
            let handle = try FileHandle(forWritingTo: url)
            try handle.truncate(atOffset: 0)
            return handle
        }
        let out = try handle(output), err = try handle(errors)
        defer { try? out?.close(); try? err?.close() }
        return try await ProcessRunner.run("/usr/bin/bsdtar", arguments, standardOutput: out ?? FileHandle.nullDevice,
                                           standardError: err, environment: bsdtarEnvironment)
    }

    /// A Finder-launched app has no LANG, and bsdtar then octal-escapes every non-ASCII name ("caf\303\251.txt").
    static let bsdtarEnvironment = ["LC_ALL": "en_US.UTF-8"]

    /// An entry path as a bsdtar member pattern: extract treats names as globs, so "report[1].txt" would
    /// otherwise match "report1.txt".
    static func memberPattern(_ path: String) -> String {
        var escaped = ""
        for character in path {
            if "\\*?[".contains(character) { escaped.append("\\") }
            escaped.append(character)
        }
        return escaped
    }

    /// Names to archive in create mode, where "--" does not stop bsdtar reading "@name" as another archive
    /// to copy or "-Cdir" as an option. Those get "./" in front, and `-s` takes it off again in the archive.
    static func createOperands(_ names: [String]) -> [String] {
        let risky = names.contains { $0.hasPrefix("@") || $0.hasPrefix("-") }
        let operands = names.map { $0.hasPrefix("@") || $0.hasPrefix("-") ? "./" + $0 : $0 }
        return (risky ? ["-s", ",^\\./,,"] : []) + ["--"] + operands
    }
}
