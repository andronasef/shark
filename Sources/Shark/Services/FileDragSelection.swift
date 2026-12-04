import Foundation

enum FileDragSelection {
    static func urls(dragged: URL, selected: Set<URL>, ordered: [URL]) -> [URL] {
        guard selected.contains(dragged) else { return [dragged] }
        return normalized(ordered.filter { selected.contains($0) })
    }

    /// Where an item lives: "" for this Mac, else the server (`user@host:port`), plus its path. The same
    /// path on two servers is never the same item.
    private struct Place: Hashable {
        var server: String
        var path: String
    }

    /// The URL in its one canonical form and its place. Other schemes (http, ...) are not files: nil.
    private static func resolved(_ url: URL) -> (url: URL, place: Place)? {
        if url.isFileURL {
            let url = url.standardizedFileURL
            return (url, Place(server: "", path: url.path))
        }
#if Sparkle
        if let location = SFTPLocation(url: url) {
            return (location.url, Place(server: "\(location.server.destination):\(location.server.effectivePort)", path: location.path))
        }
#endif
        return nil
    }

    /// External drags can contain duplicates, or both a directory and its children. file and sftp URLs are kept.
    static func normalized(_ urls: [URL]) -> [URL] {
        var seen = Set<URL>()
        let unique = urls.compactMap(resolved).filter { seen.insert($0.url).inserted }
        let selected = Set(unique.map(\.place))
        return unique.filter { candidate in
            var path = candidate.place.path
            while path != "/" && !path.isEmpty {
                path = (path as NSString).deletingLastPathComponent
                if selected.contains(Place(server: candidate.place.server, path: path)) { return false }
            }
            return true
        }.map(\.url)
    }

    /// A drop that would leave everything where it is: items dropped back into their own folder
    /// (or onto themselves) without ⌥ to copy. Declining it lets the drag image slide home.
    static func changesNothing(_ urls: [URL], into directory: URL, copying: Bool) -> Bool {
        let urls = normalized(urls)
        guard !urls.isEmpty else { return false }
#if Sparkle
        // A server compares server and path only: there are no symlinks to resolve from here.
        if let target = SFTPLocation(url: directory) {
            return urls.allSatisfy { url in
                guard let item = SFTPLocation(url: url), item.server == target.server else { return false }
                return item == target || (!copying && item.parent == target)
            }
        }
#endif
        guard directory.isFileURL else { return false }
        let target = directory.standardizedFileURL.resolvingSymlinksInPath().path
        return urls.allSatisfy { url in
            guard url.isFileURL else { return false }
            let item = url.resolvingSymlinksInPath()
            return item.path == target || (!copying && item.deletingLastPathComponent().path == target)
        }
    }

    /// Whether a drop copies or moves. On this Mac: moves within a volume, copies across volumes. To or
    /// from a server: copies. Inside one server: moves, since that is a rename there. ⌥ forces a copy and
    /// ⌘ a move, everywhere. `sameVolume` is only asked about Mac to Mac drops.
    static func dropMode(_ urls: [URL], into directory: URL, option: Bool, command: Bool,
                         sameVolume: (URL, URL) -> Bool) -> TransferMode {
        if option { return .copy }
        if command { return .move }
        if !directory.isFileURL || urls.contains(where: { !$0.isFileURL }) {
#if Sparkle
            if let target = SFTPLocation(url: directory),
               urls.allSatisfy({ SFTPLocation(url: $0)?.server == target.server }) { return .move }
#endif
            return .copy
        }
        return urls.contains { !sameVolume($0, directory) } ? .copy : .move
    }

    /// A folder dropped into itself or something inside it, on a server. (The Mac refuses that itself.)
    static func dropsIntoItself(_ urls: [URL], into directory: URL) -> Bool {
#if Sparkle
        guard let target = SFTPLocation(url: directory) else { return false }
        return normalized(urls).contains { url in
            guard let item = SFTPLocation(url: url), item.server == target.server else { return false }
            return item.path == "/" || target.path == item.path || target.path.hasPrefix(item.path + "/")
        }
#else
        return false
#endif
    }
}
