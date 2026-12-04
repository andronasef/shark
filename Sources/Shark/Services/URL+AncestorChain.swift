import Foundation

extension URL {
    /// Directories from "/" down to this URL, inclusive. Built from path components so it always
    /// terminates: repeatedly calling `deletingLastPathComponent()` on "/" can climb "/../../.."
    /// forever, which hung the path bar when the current folder was the disk root.
    var ancestorChain: [URL] {
        #if Sparkle
        // A server folder is a chain of sftp URLs on the same server; file URLs would point at this Mac.
        if let remote = SFTPLocation(url: self) { return remote.ancestors.map(\.url) }
        #endif
        let standardized = standardizedFileURL
        var cursor = URL(fileURLWithPath: "/")
        var chain = [cursor]
        for component in standardized.pathComponents where component != "/" {
            cursor = cursor.appendingPathComponent(component, isDirectory: true)
            chain.append(cursor)
        }
        if chain.count > 1 { chain[chain.count - 1] = standardized }
        return chain
    }

    /// The server's name when this is a folder on a server (the path bar's first segment), else nil.
    var remoteServerName: String? {
        #if Sparkle
        return SFTPLocation(url: self)?.server.displayName
        #else
        return nil
        #endif
    }

    /// Path bar tooltip: `user@host:/path` on a server (`:port` only when not 22), the plain path otherwise.
    var pathBarTooltip: String {
        #if Sparkle
        if let remote = SFTPLocation(url: self) { return remote.displayPath }
        #endif
        return path
    }

    /// What Copy Path puts on the clipboard: the server path, not the sftp URL, for a server folder.
    var copyablePath: String {
        #if Sparkle
        if let remote = SFTPLocation(url: self) { return remote.path }
        #endif
        return path
    }
}
