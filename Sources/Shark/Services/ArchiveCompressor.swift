import Foundation

/// The kinds of archive Shark writes. RAR is read only: writing it needs WinRAR's licensed tool.
public enum ArchiveFormat: String, CaseIterable, Identifiable, Sendable {
    case zip
    case sevenZip = "7z"
    case tarGz = "tar.gz"
    case tarXz = "tar.xz"

    public var id: String { rawValue }
    public var fileExtension: String { rawValue }
    public var title: String { self == .zip ? "ZIP" : rawValue }
    /// bsdtar writes AES-256 encryption for ZIP only.
    public var supportsPassword: Bool { self == .zip }

    /// The format of an existing archive Shark can rewrite, from its name; nil for read-only kinds (RAR, plain tar…).
    public static func of(_ url: URL) -> ArchiveFormat? {
        let name = url.lastPathComponent.lowercased()
        if name.hasSuffix(".zip") { return .zip }
        if name.hasSuffix(".7z") { return .sevenZip }
        if name.hasSuffix(".tar.gz") || name.hasSuffix(".tgz") { return .tarGz }
        if name.hasSuffix(".tar.xz") || name.hasSuffix(".txz") { return .tarXz }
        return nil
    }

    var formatArguments: [String] {
        switch self {
        case .zip: return ["--format", "zip"]
        case .sevenZip: return ["--format", "7zip"]
        case .tarGz: return ["-z"]
        case .tarXz: return ["-J"]
        }
    }

    fileprivate func levelOption(_ level: CompressionLevel) -> String {
        switch self {
        case .zip: return level == .store ? "zip:compression=store" : "zip:compression-level=\(level.value)"
        case .sevenZip: return level == .store ? "7zip:compression=store" : "7zip:compression-level=\(level.value)"
        case .tarGz: return "gzip:compression-level=\(level.value)"
        case .tarXz: return "xz:compression-level=\(level.value)"
        }
    }
}

public enum CompressionLevel: String, CaseIterable, Identifiable, Sendable {
    case store, fast, normal, best
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .store: return "No Compression"
        case .fast: return "Fast"
        case .normal: return "Normal"
        case .best: return "Smallest"
        }
    }
    var value: Int { [.store: 0, .fast: 1, .normal: 6, .best: 9][self] ?? 6 }
}

public struct CompressionOptions: Sendable, Equatable {
    /// The archive's name without extension; ignored when `separate` gives each item its own.
    public var name: String
    public var format: ArchiveFormat = .zip
    public var level: CompressionLevel = .normal
    /// AES-256; used only when the format supports it.
    public var password: String = ""
    public var separate = false
    /// Leaves out .DS_Store, ._ files and Finder metadata, which show up as clutter on Windows and Linux.
    public var excludeMacFiles = true

    public init(name: String) { self.name = name }
}

/// Writes archives with the `bsdtar` that ships with macOS. Output is staged privately and only
/// moved beside the items once complete, under a name that does not replace anything.
public enum ArchiveCompressor {
    /// The name an archive of `items` gets by default: the item's name, or "Archive" for several.
    public static func defaultName(for items: [URL]) -> String {
        items.count == 1 ? ArchiveExtractor.baseName(of: items[0]) : "Archive"
    }

    static func arguments(for options: CompressionOptions, output: URL, parent: URL, names: [String]) -> [String] {
        var arguments = ["-c", "-f", output.path] + options.format.formatArguments
        var settings = [options.format.levelOption(options.level)]
        let encrypt = options.format.supportsPassword && !options.password.isEmpty
        if encrypt { settings.append("zip:encryption=aes256") }
        arguments += ["--options", settings.joined(separator: ",")]
        // ponytail: bsdtar takes the passphrase only on its command line, where `ps` shows it to every local
        // user while the archive is written. Moving to libarchive's passphrase callback would hide it.
        if encrypt { arguments += ["--passphrase", options.password] }
        if options.excludeMacFiles {
            arguments += ["--no-mac-metadata"]
            for pattern in [".DS_Store", "._*", "__MACOSX", ".localized"] { arguments += ["--exclude", pattern] }
        }
        return arguments + ["-C", parent.path] + ArchiveExtractor.createOperands(names)
    }

    /// Compresses `items` (all in one folder) beside them. Returns the archives made.
    public static func compress(_ items: [URL], options: CompressionOptions) async throws -> [URL] {
        guard let first = items.first else { return [] }
        let parent = first.deletingLastPathComponent()
        let groups: [(name: String, items: [URL])] = options.separate
            ? items.map { (defaultName(for: [$0]), [$0]) }
            : [(options.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? defaultName(for: items) : options.name, items)]
        var made: [URL] = []
        do {
            for group in groups {
                made.append(try await write(group.items, named: group.name, in: parent, options: options))
            }
        } catch {
            // A cancelled or failed run leaves nothing half done behind.
            for archive in made { try? FileManager.default.removeItem(at: archive) }
            throw error
        }
        return made
    }

    private static func write(_ items: [URL], named name: String, in parent: URL, options: CompressionOptions) async throws -> URL {
        let fileManager = FileManager.default
        let staging = (try? fileManager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: parent, create: true))
            ?? fileManager.temporaryDirectory.appendingPathComponent("shark-compress-\(UUID().uuidString)", isDirectory: true)
        try? fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: staging) }
        let output = staging.appendingPathComponent("archive")
        let errors = staging.appendingPathComponent("errors.txt")
        fileManager.createFile(atPath: errors.path, contents: nil)
        let errorHandle = try FileHandle(forWritingTo: errors)
        let status = try await ProcessRunner.run("/usr/bin/bsdtar",
                                                 arguments(for: options, output: output, parent: parent, names: items.map(\.lastPathComponent)),
                                                 standardOutput: FileHandle.nullDevice, standardError: errorHandle,
                                                 environment: ArchiveExtractor.bsdtarEnvironment)
        try? errorHandle.close()
        try Task.checkCancellation()
        guard status == 0 else {
            let reason = ((try? String(contentsOf: errors, encoding: .utf8)) ?? "").split(separator: "\n").first.map(String.init)
            throw NSError(domain: "ArchiveCompressor", code: Int(status), userInfo: [NSLocalizedDescriptionKey:
                reason ?? L10n.format("Compression failed with status %d", status)])
        }
        let destination = uniqueURL(in: parent, base: name, extension: options.format.fileExtension)
        try fileManager.moveItem(at: output, to: destination)
        return destination
    }

    /// "name.zip", then "name 2.zip", "name 3.zip"…
    static func uniqueURL(in folder: URL, base: String, extension ext: String) -> URL {
        var candidate = folder.appendingPathComponent("\(base).\(ext)")
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(base) \(number).\(ext)")
            number += 1
        }
        return candidate
    }
}
