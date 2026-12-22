import Foundation

/// Shared state of one running copy: byte counts for progress, plus Pause and Cancel.
/// Written from the copy thread and read from the UI, so everything goes through one lock.
public final class TransferControl: @unchecked Sendable {
    private let condition = NSCondition()
    private var total: Int64 = 0
    private var done: Int64 = 0
    private var paused = false
    private var cancelled = false
    private var current = ""
    public let startedAt = Date()
    public let title: String

    public init(title: String) { self.title = title }

    public struct Snapshot: Sendable {
        public let total: Int64, done: Int64
        public let isPaused: Bool
        public let current: String
        public let elapsed: TimeInterval
        public var fraction: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }
        /// Average over the whole run, pauses included in `elapsed`, so it errs slow rather than fast.
        public var bytesPerSecond: Double { elapsed > 0.5 ? Double(done) / elapsed : 0 }
        public var secondsRemaining: Double? { bytesPerSecond > 0 ? Double(total - done) / bytesPerSecond : nil }
    }

    public var snapshot: Snapshot {
        condition.lock(); defer { condition.unlock() }
        return Snapshot(total: total, done: done, isPaused: paused, current: current, elapsed: Date().timeIntervalSince(startedAt))
    }

    public var isCancelled: Bool { condition.lock(); defer { condition.unlock() }; return cancelled }
    public func addTotal(_ bytes: Int64) { condition.lock(); total += bytes; condition.unlock() }
    public func addDone(_ bytes: Int64) { condition.lock(); done += bytes; condition.unlock() }
    public func setCurrent(_ name: String) { condition.lock(); current = name; condition.unlock() }
    public func setPaused(_ value: Bool) { condition.lock(); paused = value; condition.broadcast(); condition.unlock() }
    public func cancel() { condition.lock(); cancelled = true; condition.broadcast(); condition.unlock() }

    /// Blocks the copy thread while paused. Returns false once cancelled.
    func checkpoint() -> Bool {
        condition.lock(); defer { condition.unlock() }
        while paused && !cancelled { condition.wait() }
        return !cancelled
    }
}

/// Copies with the system's own `copyfile`, so metadata, clones and links behave as in Finder,
/// and its progress callback gives byte counts plus a place to pause or cancel.
enum FileCopier {
    private final class Context {
        let control: TransferControl?
        let source: String
        var lastCopied: off_t = 0
        var reported: Int64 = 0
        /// errno of the first item that could not be copied.
        var failure: Int32?
        /// Copied folders whose lock, permissions or ACL were lifted so their contents could be written.
        var unlocked: [(source: String, copy: String)] = []
        init(_ control: TransferControl?, source: String) { self.control = control; self.source = source }
    }

    // copyfile.h values, spelled out because the flag macros are not all imported into Swift.
    private static let flagAll: UInt32 = 0xF          // ACL | STAT | XATTR | DATA
    private static let flagSecurity: UInt32 = 0x3     // ACL | STAT
    private static let flagRecursive: UInt32 = 1 << 15
    private static let flagNoFollow: UInt32 = (1 << 18) | (1 << 19)
    private static let flagExclusive: UInt32 = 1 << 17
    private static let flagClone: UInt32 = 1 << 24
    private static let renameExclusive: UInt32 = 0x4   // RENAME_EXCL in <sys/stdio.h>
    private static let stateStatusCB: UInt32 = 6
    private static let stateStatusCtx: UInt32 = 7
    private static let stateCopied: UInt32 = 8

    private static let callback: copyfile_callback_t = { what, stage, state, source, copy, ctx in
        guard let ctx else { return 0 }
        let context = Unmanaged<Context>.fromOpaque(ctx).takeUnretainedValue()
        // Continuing after an error makes a recursive copy skip that item and still report success.
        if stage == 3 /* ERR */ {
            if context.failure == nil { context.failure = errno == 0 ? EIO : errno }
            return 2 /* QUIT */
        }
        // Sockets and pipes hold no data and `copyfile` can't copy them: leave them out instead of failing the folder.
        if what == 1 /* RECURSE_FILE */, stage == 1 /* START */, let source, String(cString: source) != context.source {
            var info = stat()
            if lstat(source, &info) == 0, [S_IFSOCK, S_IFIFO].contains(info.st_mode & S_IFMT) { return 1 /* SKIP */ }
        }
        // A folder gets its lock and permissions before its contents, which then could not be written.
        if what == 2 /* RECURSE_DIR */, stage == 2 /* FINISH */, let source, let copy {
            let path = String(cString: copy)
            if unlock(path) { context.unlocked.append((String(cString: source), path)) }
        }
        guard let control = context.control else { return 0 }
        if what == 4 /* COPY_DATA */, stage == 4 /* PROGRESS */ {
            var copied: off_t = 0
            copyfile_state_get(state, stateCopied, &copied)
            let delta = copied >= context.lastCopied ? copied - context.lastCopied : copied
            context.lastCopied = copied
            context.reported += Int64(delta)
            control.addDone(Int64(delta))
        } else if what == 1 /* RECURSE_FILE */, stage == 1 /* START */ {
            context.lastCopied = 0
        }
        return control.checkpoint() ? 0 : 2 /* QUIT */
    }

    /// Lifts whatever keeps `path` from being changed or renamed: the Locked flag, a deny ACL, a read-only
    /// folder. Returns true when something was lifted, so `restoreAccess` can put it back.
    private static func unlock(_ path: String) -> Bool {
        var info = stat()
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT != S_IFLNK else { return false }
        var changed = false
        let locks = UInt32(UF_IMMUTABLE | UF_APPEND)
        if info.st_flags & locks != 0 { changed = lchflags(path, info.st_flags & ~locks) == 0 }
        if let acl = acl_get_link_np(path, ACL_TYPE_EXTENDED) {
            acl_free(UnsafeMutableRawPointer(acl))
            if let empty = acl_init(1) {
                if acl_set_link_np(path, ACL_TYPE_EXTENDED, empty) == 0 { changed = true }
                acl_free(UnsafeMutableRawPointer(empty))
            }
        }
        if info.st_mode & S_IFMT == S_IFDIR, info.st_mode & S_IRWXU != S_IRWXU {
            if chmod(path, (info.st_mode & 0o7777) | S_IRWXU) == 0 { changed = true }
        }
        return changed
    }

    /// Gives a finished copy its source's flags, permissions, ACL and dates again.
    private static func restoreAccess(from source: String, to copy: String) {
        _ = copyfile(source, copy, nil, flagSecurity | flagNoFollow)
    }

    /// Removes an unfinished copy, including locked items inside it that a plain delete refuses.
    private static func discard(_ scratch: URL) {
        _ = unlock(scratch.path)
        if let items = FileManager.default.enumerator(atPath: scratch.path) {
            for case let item as String in items { _ = unlock(scratch.path + "/" + item) }
        }
        try? FileManager.default.removeItem(at: scratch)
    }

    /// Bytes under `url`, for the progress denominator.
    static func totalSize(of urls: [URL]) -> Int64 {
        var sum: Int64 = 0
        for url in urls {
            let keys: Set<URLResourceKey> = [.fileSizeKey, .isRegularFileKey]
            if let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys)) {
                for case let file as URL in e {
                    sum += Int64((try? file.resourceValues(forKeys: keys).fileSize) ?? 0)
                }
            }
            sum += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return sum
    }

    /// Copies off the calling actor. The copy is made under a private name beside `target` and renamed
    /// into place only when complete, so a cancel or failure removes it without ever touching `target`.
    /// EEXIST means `target` belongs to someone else and was left alone.
    static func copy(_ source: URL, to target: URL, control: TransferControl?) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                done.resume(with: Result { try copySync(source, to: target, control: control) })
            }
        }
    }

    private static func copySync(_ source: URL, to target: URL, control: TransferControl?) throws {
        if control?.checkpoint() == false { throw CancellationError() }
        var info = stat()
        if lstat(target.path, &info) == 0 { throw POSIXError(.EEXIST) }
        control?.setCurrent(source.lastPathComponent)
        let scratch = target.deletingLastPathComponent().appendingPathComponent(".shark-copy-\(UUID().uuidString)")
        let context = Context(control, source: source.path)
        let state = copyfile_state_alloc()
        defer { copyfile_state_free(state) }
        copyfile_state_set(state, stateStatusCB, unsafeBitCast(callback, to: UnsafeRawPointer.self))
        copyfile_state_set(state, stateStatusCtx, Unmanaged.passUnretained(context).toOpaque())
        let result = copyfile(source.path, scratch.path, state, flagAll | flagRecursive | flagNoFollow | flagExclusive | flagClone)
        if result != 0 {
            let code = errno
            discard(scratch)
            if let failure = context.failure { throw POSIXError(POSIXErrorCode(rawValue: failure) ?? .EIO) }
            if control?.isCancelled == true || code == ECANCELED { throw CancellationError() }
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
        // Deepest first: locking a folder before its contents are done would block them again.
        for (from, copy) in context.unlocked.reversed() where copy != scratch.path { restoreAccess(from: from, to: copy) }
        // A locked item can't be renamed, so the item itself gets its lock back only once it is in place.
        let relock = unlock(scratch.path) || context.unlocked.contains { $0.copy == scratch.path }
        // Publish without replacing anything. Volumes without exclusive rename (some network shares) get a plain one.
        var published = renamex_np(scratch.path, target.path, renameExclusive)
        if published != 0, errno == ENOTSUP || errno == EINVAL, lstat(target.path, &info) != 0 {
            published = rename(scratch.path, target.path)
        }
        if published != 0 {
            let code = errno
            discard(scratch)
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
        if relock { restoreAccess(from: source.path, to: target.path) }
        // A clone copies instantly and reports no progress: count what was not reported.
        if let control {
            let size = totalSize(of: [source])
            if size > context.reported { control.addDone(size - context.reported) }
        }
    }
}
