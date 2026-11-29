import Foundation

enum FileDragSelection {
    static func urls(dragged: URL, selected: Set<URL>, ordered: [URL]) -> [URL] {
        guard selected.contains(dragged) else { return [dragged] }
        return normalized(ordered.filter { selected.contains($0) })
    }

    /// External drags can contain duplicates, or both a directory and its children.
    static func normalized(_ urls: [URL]) -> [URL] {
        var seen = Set<URL>()
        let unique = urls.filter(\.isFileURL).map(\.standardizedFileURL).filter { seen.insert($0).inserted }
        let selectedPaths = Set(unique.map(\.path))
        return unique.filter { candidate in
            var path = candidate.path
            while path != "/" && !path.isEmpty {
                path = (path as NSString).deletingLastPathComponent
                if selectedPaths.contains(path) { return false }
            }
            return true
        }
    }

    /// A drop that would leave everything where it is: items dropped back into their own folder
    /// (or onto themselves) without ⌥ to copy. Declining it lets the drag image slide home.
    static func changesNothing(_ urls: [URL], into directory: URL, copying: Bool) -> Bool {
        let urls = normalized(urls)
        let target = directory.standardizedFileURL.resolvingSymlinksInPath().path
        return !urls.isEmpty && urls.allSatisfy { url in
            let item = url.resolvingSymlinksInPath()
            return item.path == target || (!copying && item.deletingLastPathComponent().path == target)
        }
    }
}
