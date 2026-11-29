import Foundation
import SwiftUI

/// A Finder tag: a name and one of Finder's seven label colors (0 = none).
public struct FileTag: Hashable, Sendable, Codable {
    public let name: String
    public let color: Int

    public init(name: String, color: Int = 0) {
        self.name = name
        self.color = (0...7).contains(color) ? color : 0
    }

    /// Finder's standard tags, in its order (color index 6 is red, 7 orange, and so on).
    public static let standard: [FileTag] = [
        FileTag(name: "Red", color: 6), FileTag(name: "Orange", color: 7), FileTag(name: "Yellow", color: 5),
        FileTag(name: "Green", color: 2), FileTag(name: "Blue", color: 4), FileTag(name: "Purple", color: 3),
        FileTag(name: "Gray", color: 1),
    ]

    /// Finder matches tag names without regard to case: "red" is Red, not a new tag.
    public static func sameName(_ a: String, _ b: String) -> Bool { a.caseInsensitiveCompare(b) == .orderedSame }

    /// The tag a typed `name` means: one already on the item, else a standard one, else a plain new tag.
    public static func resolve(_ name: String, among existing: [FileTag] = []) -> FileTag {
        existing.first { sameName($0.name, name) } ?? standard.first { sameName($0.name, name) } ?? FileTag(name: name)
    }

    /// A custom color from Settings › Tags when there is one, else Finder's color for the index.
    @MainActor
    public var swiftUIColor: Color {
        TagLibrary.shared.customColor(for: name) ?? standardColor
    }

    public var standardColor: Color {
        switch color {
        case 1: return .gray
        case 2: return .green
        case 3: return .purple
        case 4: return .blue
        case 5: return .yellow
        case 6: return .red
        case 7: return .orange
        default: return Color.secondary.opacity(0.6)
        }
    }

    /// The name shown to the user; Finder's standard names are translated.
    public var displayName: String {
        Self.standard.contains { $0.name == name } ? L10n.text(name) : name
    }
}

/// A tag write that failed part way. `changed` is what was already written, so it can still be undone.
public struct PartialTagWrite: Error, LocalizedError {
    public let changed: [(url: URL, previous: [FileTag])]
    public let underlying: any Error
    public var errorDescription: String? { underlying.localizedDescription }
}

/// Reads and writes the same extended attribute Finder and Spotlight use for tags
/// (`com.apple.metadata:_kMDItemUserTags`, a plist of "Name\nColor" strings).
public enum TagStore {
    static let attribute = "com.apple.metadata:_kMDItemUserTags"

    public static func read(_ url: URL) -> [FileTag] {
        url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return [] }
            let size = getxattr(path, attribute, nil, 0, 0, XATTR_NOFOLLOW)
            guard size > 0 else { return [] }
            var data = Data(count: size)
            let read = data.withUnsafeMutableBytes { getxattr(path, attribute, $0.baseAddress, size, 0, XATTR_NOFOLLOW) }
            guard read == size else { return [] }
            return decode(data)
        }
    }

    static func decode(_ data: Data) -> [FileTag] {
        guard let strings = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String] else { return [] }
        return strings.map { entry in
            let parts = entry.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            let name = String(parts[0])
            if parts.count > 1, let color = Int(parts[1]) { return FileTag(name: name, color: color) }
            return FileTag(name: name, color: FileTag.standard.first { $0.name == name }?.color ?? 0)
        }
    }

    static func encode(_ tags: [FileTag]) -> Data? {
        let strings = tags.map { $0.color == 0 ? $0.name : "\($0.name)\n\($0.color)" }
        return try? PropertyListSerialization.data(fromPropertyList: strings, format: .binary, options: 0)
    }

    public static func write(_ tags: [FileTag], to url: URL) throws {
        try url.withUnsafeFileSystemRepresentation { path in
            guard let path else { throw CocoaError(.fileNoSuchFile) }
            if tags.isEmpty {
                if removexattr(path, attribute, XATTR_NOFOLLOW) != 0, errno != ENOATTR { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
                return
            }
            guard let data = encode(tags) else { throw CocoaError(.propertyListWriteInvalid) }
            let result = data.withUnsafeBytes { setxattr(path, attribute, $0.baseAddress, data.count, 0, XATTR_NOFOLLOW) }
            if result != 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        }
    }

    /// Adds `tag` to every item unless all of them have it, in which case it is removed from all.
    /// Returns each changed item's previous tags so the change can be undone.
    @discardableResult
    public static func toggle(_ tag: FileTag, on urls: [URL]) throws -> [(url: URL, previous: [FileTag])] {
        let current = urls.map { ($0, read($0)) }
        let allHave = current.allSatisfy { $0.1.contains { FileTag.sameName($0.name, tag.name) } }
        var changed: [(url: URL, previous: [FileTag])] = []
        for (url, tags) in current {
            var updated = tags.filter { !FileTag.sameName($0.name, tag.name) }
            if !allHave { updated.append(tag) }
            do { try write(updated, to: url) } catch { throw PartialTagWrite(changed: changed, underlying: error) }
            changed.append((url: url, previous: tags))
        }
        return changed
    }

    /// Sets exactly `names` as the tags of every item, keeping the color an item already had for a name.
    public static func set(names: [String], on urls: [URL]) throws -> [(url: URL, previous: [FileTag])] {
        var changed: [(url: URL, previous: [FileTag])] = []
        for url in urls {
            let tags = read(url)
            let updated = names.map { FileTag.resolve($0, among: tags) }
            do { try write(updated, to: url) } catch { throw PartialTagWrite(changed: changed, underlying: error) }
            changed.append((url: url, previous: tags))
        }
        return changed
    }
}
