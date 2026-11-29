import AppKit
import UniformTypeIdentifiers

/// Get Info edits that are plain file metadata: the Finder comment, the Locked flag, and the
/// system-wide default app for a file type. Nothing here keeps its own copy of any of it.
enum FileInfoService {
    static let commentAttribute = "com.apple.metadata:kMDItemFinderComment"

    static func comment(of url: URL) -> String? {
        let size = getxattr(url.path, commentAttribute, nil, 0, 0, 0)
        guard size > 0 else { return nil }
        var data = Data(count: size)
        let read = data.withUnsafeMutableBytes { getxattr(url.path, commentAttribute, $0.baseAddress, size, 0, 0) }
        guard read > 0, let value = try? PropertyListSerialization.propertyList(from: data, format: nil) as? String else { return nil }
        return value
    }

    /// An empty comment removes the attribute, as Finder does.
    static func setComment(_ text: String, on url: URL) throws {
        if text.isEmpty {
            if removexattr(url.path, commentAttribute, 0) != 0, errno != ENOATTR { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            return
        }
        let data = try PropertyListSerialization.data(fromPropertyList: text, format: .binary, options: 0)
        let status = data.withUnsafeBytes { setxattr(url.path, commentAttribute, $0.baseAddress, data.count, 0, 0) }
        if status != 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    static func isLocked(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isUserImmutableKey]).isUserImmutable) ?? false
    }

    static func setLocked(_ locked: Bool, on url: URL) throws {
        var url = url
        var values = URLResourceValues()
        values.isUserImmutable = locked
        try url.setResourceValues(values)
    }

    /// Apps that can open every one of `urls`, the system default first. Like the Open With menu,
    /// this is for files only: folders and packages get none, so Change All can't retarget every folder.
    @MainActor
    static func apps(toOpen urls: [URL]) -> (defaultApp: URL?, apps: [URL]) {
        var common = OpenWithService.applications(for: urls.map(FileItem.describing))
        guard !common.isEmpty else { return (nil, []) }
        let types = Set(urls.map(OpenWithService.contentTypeKey(for:))).compactMap { UTType($0) }
        let defaults = Set(types.compactMap { NSWorkspace.shared.urlForApplication(toOpen: $0) })
        let defaultApp = defaults.count == 1 ? defaults.first : nil
        if let defaultApp, let index = common.firstIndex(of: defaultApp) {
            common.remove(at: index)
            common.insert(defaultApp, at: 0)
        }
        return (defaultApp, common)
    }

    static func contentType(of url: URL) -> UTType? {
        try? url.resourceValues(forKeys: [.contentTypeKey]).contentType
    }

    /// Makes `app` the default for the type of each file (what Finder's Change All does). macOS asks
    /// the user to confirm. Returns the failure text per file; an empty result means all succeeded.
    static func setDefaultApp(_ app: URL, for urls: [URL]) async -> [URL: String] {
        var failures: [URL: String] = [:]
        var handled: [UTType: String?] = [:]
        for url in urls {
            guard let type = contentType(of: url) else { failures[url] = L10n.text("The file type is unknown."); continue }
            if handled[type] == nil {
                do { try await NSWorkspace.shared.setDefaultApplication(at: app, toOpen: type); handled[type] = .some(nil) }
                catch { handled[type] = .some(error.localizedDescription) }
            }
            if let message = handled[type] ?? nil { failures[url] = message }
        }
        return failures
    }

    /// "3 Plain Text Document, 2 JPEG image", most common first.
    static func kindSummary(_ items: [FileItem]) -> String {
        Dictionary(grouping: items, by: \.kindDescription)
            .sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }
            .map { "\($0.value.count) \($0.key)" }
            .joined(separator: ", ")
    }
}
