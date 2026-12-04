import Foundation

public enum CollisionChoice: Sendable, Equatable {
    case replace, keepBoth, skip, stop, merge
}

public enum TransferMode: Sendable {
    case move, copy
}

/// What the user is doing, for wording only (the sheet's question, the Undo menu title).
/// Extract and Put Back are moves mechanically, but must not read as "moving".
public enum TransferPurpose: Sendable {
    case move, copy, extract, putBack

    init(_ mode: TransferMode) { self = mode == .move ? .move : .copy }

    var undoName: String {
        switch self {
        case .move: return L10n.text("Move")
        case .copy: return L10n.text("Copy")
        case .extract: return L10n.text("Extract")
        case .putBack: return L10n.text("Put Back")
        }
    }
}

/// What the user is asked when a name is already taken in the destination.
public struct CollisionPrompt: Identifiable, Sendable {
    public let id = UUID()
    public let incoming: FileItem
    public let existing: FileItem
    public let purpose: TransferPurpose
    /// Both are real folders (not packages or links), so their contents can be combined.
    public let canMerge: Bool
    /// More conflicts may follow, so "Apply to all" is worth offering.
    public let mayRepeat: Bool
}

public typealias CollisionHandler = @Sendable (CollisionPrompt) async -> (choice: CollisionChoice, applyToAll: Bool)

public struct TransferResult: Sendable {
    /// Every change made, in order. Completed work stays here when the run stops or fails.
    public var actions: [FileUndoAction] = []
    public var stopped = false
    public var error: (any Error)?
    /// Set by `transfer`; names the undo step. Without it the caller's `mode` decides.
    public var purpose: TransferPurpose?

    /// One undo step for the whole transfer.
    public func undoAction(for mode: TransferMode) -> FileUndoAction? {
        let name = (purpose ?? TransferPurpose(mode)).undoName
        switch actions.count {
        case 0: return nil
        case 1 where actions[0].actionDescription == name: return actions[0]
        default: return .batch(name: name, actions: actions)
        }
    }
}

extension FileItem {
    /// A snapshot for the conflict dialog.
    static func describing(_ url: URL) -> FileItem {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey, .fileSizeKey,
                                         .contentModificationDateKey, .creationDateKey, .localizedTypeDescriptionKey]
        let values = try? url.resourceValues(forKeys: keys)
        let isLink = values?.isSymbolicLink ?? false
        return FileItem(
            url: url,
            name: url.lastPathComponent,
            isDirectory: !isLink && (values?.isDirectory ?? false),
            isPackage: values?.isPackage ?? false,
            isSymlink: isLink,
            fileSize: Int64(values?.fileSize ?? 0),
            dateModified: values?.contentModificationDate ?? Date(),
            dateCreated: values?.creationDate ?? Date(),
            kindDescription: values?.localizedTypeDescription ?? ""
        )
    }
}

/// A failed Replace could not put the old item back; it is still in the Trash.
struct ReplaceRollbackError: LocalizedError {
    let underlying: any Error
    let original: URL

    var errorDescription: String? {
        L10n.format("%@ The original “%@” was left in the Trash.", underlying.localizedDescription, L10n.literal(original.lastPathComponent))
    }
}

private struct TransferRun {
    let mode: TransferMode
    let purpose: TransferPurpose
    let mayRepeat: Bool
    let resolve: CollisionHandler
    let control: TransferControl?
    var folderSticky: CollisionChoice?
    var fileSticky: CollisionChoice?
    var actions: [FileUndoAction] = []
    var stopped = false
}

extension FileOperationsService {
    /// Moves or copies `items` into `destinationDir`, asking `resolve` whenever a name is taken.
    ///
    /// With no name clash this is the all-or-nothing `move` / `copy`. With clashes the items are
    /// handled one at a time: nothing is ever deleted (Replace sends the old item to the Trash),
    /// and a Stop or a failure keeps what was already done, recorded in the result for undo.
    /// `name` gives a single item a different name at its destination (Put Back uses the original
    /// name of an item the Trash renamed); the clash flow runs for it even when nothing is in the way.
    public func transfer(items: [URL], to destinationDir: URL, mode: TransferMode, name: String? = nil,
                         purpose: TransferPurpose? = nil,
                         resolve: @escaping CollisionHandler, control: TransferControl? = nil) async -> TransferResult {
        let dir = destinationDir.standardizedFileURL
        let sources = items.map(\.standardizedFileURL)
        let purpose = purpose ?? TransferPurpose(mode)
        var result = TransferResult()
        result.purpose = purpose
        // Measure beside the copy, not before it: walking a big folder first left the copy idle at "Zero KB of Zero KB".
        // ponytail: the walk runs to the end even after a cancel; stop it with a cancel check if that costs.
        if mode == .copy, let control { Task.detached(priority: .utility) { control.addTotal(FileCopier.totalSize(of: sources)) } }
        guard name != nil || hasNameClash(sources, in: dir) else {
            do {
                switch mode {
                case .move:
                    let pairs = try move(items: sources, to: dir)
                    if !pairs.isEmpty { result.actions = [.move(pairs: pairs)] }
                case .copy:
                    result.actions = [.create(urls: try await copy(items: sources, to: dir, control: control), name: L10n.text("Copy"))]
                }
            } catch {
                if let partial = error as? PartialMoveError { result.actions = [.move(pairs: partial.remainingMoves)] }
                if error is CancellationError { result.stopped = true } else { result.error = error }
            }
            return result
        }

        var run = TransferRun(mode: mode, purpose: purpose, mayRepeat: sources.count > 1, resolve: resolve, control: control)
        do {
            for item in sources where !run.stopped { try await place(item, named: name, into: dir, run: &run) }
        } catch is CancellationError {
            run.stopped = true
        } catch {
            result.error = error
        }
        result.actions = run.actions
        result.stopped = run.stopped
        return result
    }

    /// The name Keep Both gives an incoming item: "name 2", "name 3", keeping the extension.
    /// A folder has no extension: the dot in "v1.2 release" is part of its name.
    func keepBothName(for filename: String, in directory: URL, isFolder: Bool = false) -> URL {
        let name = Self.keepBothName(for: filename, isFolder: isFolder) { exists(directory.appendingPathComponent($0)) }
        return directory.appendingPathComponent(name)
    }

    /// The same naming against any listing (a server folder, say): `isTaken` says whether a name is in use.
    static func keepBothName(for filename: String, isFolder: Bool, isTaken: (String) -> Bool) -> String {
        let ext = isFolder ? "" : (filename as NSString).pathExtension
        let base = isFolder ? filename : (filename as NSString).deletingPathExtension
        var counter = 2
        while true {
            let name = ext.isEmpty ? "\(base) \(counter)" : "\(base) \(counter).\(ext)"
            if !isTaken(name) { return name }
            counter += 1
        }
    }

    /// True when any item would land on an existing name, or two items share a name.
    private func hasNameClash(_ items: [URL], in dir: URL) -> Bool {
        var seen = Set<String>()
        for item in items where !Self.isSameFolder(item.deletingLastPathComponent(), dir) {
            let name = item.lastPathComponent
            if exists(dir.appendingPathComponent(name)) || !seen.insert(name.lowercased()).inserted { return true }
        }
        return false
    }

    /// Existence of the item itself: a dangling link still counts, and a link is never followed.
    private func exists(_ url: URL) -> Bool {
        (try? fileManager.attributesOfItem(atPath: url.path)) != nil
    }

    private func isSameItem(_ a: URL, _ b: URL) -> Bool {
        let key: Set<URLResourceKey> = [.fileResourceIdentifierKey]
        guard let ia = try? a.resourceValues(forKeys: key).fileResourceIdentifier,
              let ib = try? b.resourceValues(forKeys: key).fileResourceIdentifier else { return false }
        return ia.isEqual(ib)
    }

    /// A real folder that Merge may open. Links to folders and packages (.app, .pages) are not.
    func isPlainFolder(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey])
        return values?.isSymbolicLink != true && values?.isDirectory == true && values?.isPackage != true
    }

    private func place(_ item: URL, named newName: String? = nil, into dir: URL, run: inout TransferRun) async throws {
        let name = newName ?? item.lastPathComponent
        let destination = dir.appendingPathComponent(name)
        if Self.isSameFolder(item.deletingLastPathComponent(), dir) {
            // Already here: a move does nothing, a copy is a duplicate.
            if run.mode == .copy { try await perform(item, to: availableCopyName(for: name, in: dir, isFolder: isPlainFolder(item)), run: &run) }
            return
        }
        if Self.isSelfOrDescendant(dir, of: item) { throw FileOperationError.intoItself(name) }
        guard exists(destination) else { return try await perform(item, to: destination, run: &run) }

        let canMerge = isPlainFolder(item) && isPlainFolder(destination)
        var choice = canMerge ? run.folderSticky : run.fileSticky
        if choice == nil {
            let prompt = CollisionPrompt(incoming: .describing(item), existing: .describing(destination),
                                         purpose: run.purpose, canMerge: canMerge, mayRepeat: run.mayRepeat || canMerge)
            let answer = await run.resolve(prompt)
            choice = answer.choice
            if answer.applyToAll {
                // Merge only makes sense for folders, so it must not decide the file conflicts.
                if answer.choice == .merge { run.folderSticky = .merge } else { run.folderSticky = answer.choice; run.fileSticky = answer.choice }
            }
        }
        switch choice ?? .stop {
        case .stop:
            run.stopped = true
        case .skip:
            break
        case .keepBoth:
            try await perform(item, to: keepBothName(for: name, in: dir, isFolder: isPlainFolder(item)), run: &run)
        case .replace:
            // Replacing an item that holds the source would trash the very thing being moved.
            if Self.isSelfOrDescendant(item.deletingLastPathComponent(), of: destination) {
                throw FileOperationError.intoItself(name)
            }
            // Never trash the item being placed: it is already here under another spelling of the path.
            if isSameItem(item, destination) { return }
            var trashed: NSURL?
            try fileManager.trashItem(at: destination, resultingItemURL: &trashed)
            let recorded = run.actions.count
            if let inTrash = trashed as URL? {
                run.actions.append(.trash(restorations: [(destination, inTrash)]))
                TrashRecordStore.shared.add([(destination, inTrash)])
            }
            do {
                try await perform(item, to: destination, run: &run)
            } catch {
                // Put the old item back so a failed Replace loses nothing. If that fails too, the
                // Trash step stays recorded for undo and the error says where the original is.
                guard let inTrash = trashed as URL? else { throw error }
                do {
                    try fileManager.moveItem(at: inTrash, to: destination)
                } catch {
                    throw ReplaceRollbackError(underlying: error, original: inTrash)
                }
                TrashRecordStore.shared.remove(trashed: [inTrash])
                run.actions.removeSubrange(recorded...)
                throw error
            }
        case .merge:
            guard canMerge else { return }
            let children = try fileManager.contentsOfDirectory(at: item, includingPropertiesForKeys: nil, options: [])
            for child in children where !run.stopped { try await place(child, into: destination, run: &run) }
            // A moved-from folder that ended up empty goes to the Trash (undoable) instead of lingering.
            // One that is already in the Trash (Put Back) or in extraction staging is simply dropped:
            // trashing it would record a restoration that can never be undone, or litter the Trash.
            if run.mode == .move, !run.stopped,
               (try? fileManager.contentsOfDirectory(atPath: item.path))?.isEmpty == true {
                if run.purpose == .extract || TrashLocation.contains(item) { return try fileManager.removeItem(at: item) }
                var trashed: NSURL?
                try fileManager.trashItem(at: item, resultingItemURL: &trashed)
                if let inTrash = trashed as URL? {
                    run.actions.append(.trash(restorations: [(item, inTrash)]))
                    TrashRecordStore.shared.add([(item, inTrash)])
                }
            }
        }
    }

    private func perform(_ item: URL, to target: URL, run: inout TransferRun) async throws {
        switch run.mode {
        case .move:
            try fileManager.moveItem(at: item, to: target)
            run.actions.append(.move(pairs: [(item, target)]))
        case .copy:
            try await FileCopier.copy(item, to: target, control: run.control)
            run.actions.append(.create(urls: [target], name: L10n.text("Copy")))
        }
    }
}
