import AppKit
import Observation

/// Shark's own list of tags, shown in the sidebar, the Tags menu and Settings › Tags. Finder keeps its
/// list in a private file the App Store build cannot read, so this starts with Finder's seven colors
/// and learns every tag Shark sees on a file or writes itself.
@MainActor
@Observable
final class TagLibrary {
    static let shared = TagLibrary()
    static let changed = Notification.Name("SharkTagLibraryChanged")

    private(set) var tags: [FileTag]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let key = "tags.library.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        tags = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([FileTag].self, from: $0) } ?? FileTag.standard
    }

    func contains(_ name: String) -> Bool { tags.contains { FileTag.sameName($0.name, name) } }

    /// Adds tags Shark met on files and does not list yet, at the end.
    func learn(_ found: [FileTag]) {
        var added = false
        for tag in found where !contains(tag.name) { tags.append(tag); added = true }
        if added { save() }
    }

    /// False when the name is empty or already used.
    @discardableResult
    func add(_ tag: FileTag) -> Bool {
        guard !tag.name.isEmpty, !contains(tag.name) else { return false }
        tags.append(tag)
        save()
        return true
    }

    func replace(_ name: String, with tag: FileTag?) {
        guard let index = tags.firstIndex(where: { FileTag.sameName($0.name, name) }) else { return }
        if let tag { tags[index] = tag } else { tags.remove(at: index) }
        save()
    }

    func move(from source: IndexSet, to destination: Int) {
        tags.move(fromOffsets: source, toOffset: destination)
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(tags) { defaults.set(data, forKey: key) }
    }
}

/// Finder's color choices for a tag, in its menu order (0 = no color).
enum TagColor {
    static let all: [(index: Int, name: String)] = [
        (0, "No Color"), (6, "Red"), (7, "Orange"), (5, "Yellow"), (2, "Green"), (4, "Blue"), (3, "Purple"), (1, "Gray"),
    ]
}

/// Creating, renaming, recoloring and deleting a tag. A change to an existing tag is also written to
/// every file Shark finds with it (Spotlight, else Desktop, Documents and Downloads), as one undo step.
@MainActor
enum TagActions {
    /// Asks for a name; returns the new tag, or nil when cancelled or the name is taken.
    @discardableResult
    static func newTag(color: Int = 0) -> FileTag? {
        guard let name = SmartFolderStore.askName(title: L10n.text("New Tag"), initial: "") else { return nil }
        let tag = FileTag(name: name, color: color)
        guard TagLibrary.shared.add(tag) else { return taken(name) }
        return tag
    }

    static func rename(_ tag: FileTag) async {
        guard let name = SmartFolderStore.askName(title: L10n.format("Rename “%@”", tag.displayName), initial: tag.displayName),
              name != tag.name else { return }
        guard FileTag.sameName(name, tag.name) || !TagLibrary.shared.contains(name) else { _ = taken(name); return }
        await change(tag, to: FileTag(name: name, color: tag.color))
    }

    static func recolor(_ tag: FileTag, to color: Int) async {
        guard color != tag.color else { return }
        await change(tag, to: FileTag(name: tag.name, color: color))
    }

    static func delete(_ tag: FileTag) async {
        let urls = await files(with: tag.name)
        let alert = NSAlert()
        alert.messageText = L10n.format("Delete the tag “%@”?", tag.displayName)
        alert.informativeText = urls.isEmpty
            ? L10n.text("No files have this tag.")
            : L10n.format("It will be removed from %d files. You can undo this with Edit › Undo.", urls.count)
        alert.addButton(withTitle: L10n.text("Delete Tag")).hasDestructiveAction = true
        alert.addButton(withTitle: L10n.text("Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        await apply(nil, replacing: tag.name, on: urls)
    }

    private static func change(_ tag: FileTag, to new: FileTag) async {
        TagLibrary.shared.replace(tag.name, with: new) // show it now; finding the files can take seconds
        await apply(new, replacing: tag.name, on: await files(with: tag.name))
    }

    /// Replaces (or with nil removes) the tag named `name` in the library and on each file, keeping its
    /// place among the file's other tags. One undo step for the files.
    static func apply(_ new: FileTag?, replacing name: String, on urls: [URL], library: TagLibrary = .shared) async {
        library.replace(name, with: new)
        let changes = await Task.detached { () -> [(url: URL, before: [FileTag], after: [FileTag])] in
            urls.compactMap { url in
                let before = TagStore.read(url)
                let after = before.compactMap { FileTag.sameName($0.name, name) ? new : $0 }
                guard after != before, (try? TagStore.write(after, to: url)) != nil else { return nil }
                return (url, before, after)
            }
        }.value
        if !changes.isEmpty { FileUndoService.shared.record(.retag(changes: changes)) }
        NotificationCenter.default.post(name: TagLibrary.changed, object: nil, userInfo: ["old": name, "new": new as Any])
    }

    /// Every file with the tag: Spotlight when it answers, else the same folder scan the Tags listing uses.
    static func files(with name: String) async -> [URL] {
        let paths: [String] = await withCheckedContinuation { done in
            let search = SpotlightSearch()
            var latest: [String] = []
            search.onResults = { latest = $0 }
            search.onFinish = { _ in
                search.stop()
                done.resume(returning: latest)
            }
            search.start(predicate: SearchPredicates.tag(name), scopeURL: nil, sortKey: NSMetadataItemFSNameKey, ascending: true)
        }
        if !paths.isEmpty { return paths.map { URL(fileURLWithPath: $0) } }
        return await Task.detached {
            WorkingFolderScan.scan { url, _ in TagStore.read(url).contains { FileTag.sameName($0.name, name) } }
        }.value
    }

    private static func taken(_ name: String) -> FileTag? {
        let alert = NSAlert()
        alert.messageText = L10n.format("A tag named “%@” already exists.", name)
        alert.runModal()
        return nil
    }
}
