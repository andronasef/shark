#if Sparkle
import CryptoKit
import Foundation

/// An SSH server: where to connect, not what to browse. The destination is an argv element for
/// `ssh`/`sftp`, never part of a shell command.
struct SFTPServer: Hashable, Codable, Sendable {
    var user: String?
    var host: String
    var port: Int?

    /// `user@host`, or just `host` when ssh should pick the user (an ssh-config alias, say).
    var destination: String { user.map { "\($0)@\(host)" } ?? host }
    var effectivePort: Int { port ?? 22 }
    var displayName: String { host }
}

/// A folder or file on a server. Compare these, never the raw URLs: `URL` keeps trailing slashes and
/// encodes spaces and unicode differently depending on who built it.
struct SFTPLocation: Hashable, Sendable {
    var server: SFTPServer
    /// Absolute with no trailing slash (except "/"). Empty means the user's home folder.
    var path: String

    var isHome: Bool { path.isEmpty }

    init(server: SFTPServer, path: String) {
        self.server = server
        self.path = Self.normalized(path)
    }

    init?(url: URL) {
        guard url.scheme?.lowercased() == "sftp", let host = url.host, !host.isEmpty else { return nil }
        self.init(server: SFTPServer(user: url.user, host: host, port: url.port), path: url.path)
    }

    /// The canonical URL: port 22 left out, the path percent-encoded by URLComponents.
    var url: URL {
        var parts = URLComponents()
        parts.scheme = "sftp"
        parts.user = server.user
        parts.host = server.host
        parts.port = server.port == 22 ? nil : server.port
        parts.path = path
        return parts.url ?? URL(fileURLWithPath: path)
    }

    var parent: SFTPLocation {
        SFTPLocation(server: server, path: (path as NSString).deletingLastPathComponent)
    }

    func appending(_ name: String) -> SFTPLocation {
        SFTPLocation(server: server, path: path == "/" ? "/" + name : path + "/" + name)
    }

    private static func normalized(_ path: String) -> String {
        var path = path
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path
    }
}

/// Where a server's ssh ControlMaster socket lives. A Unix socket path holds 104 bytes and ssh adds a
/// 17-byte temporary suffix while binding, so the path may use 86.
enum SFTPControlPath {
    static let maxLength = 86

    static func path(for server: SFTPServer, in directory: String) -> String {
        let key = "\(server.destination):\(server.effectivePort)"
        let digest = SHA256.hash(data: Data(key.utf8))
        let id = digest.prefix(4).map { String(format: "%02x", $0) }.joined()
        return directory + "/" + id
    }

    /// The per-user temporary folder, which is short and already private to this user.
    static func userTempDirectory() -> String {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        let length = confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, buffer.count)
        if length > 0 {
            var path = String(decoding: buffer.prefix(length - 1).map { UInt8(bitPattern: $0) }, as: UTF8.self)
            while path.count > 1, path.hasSuffix("/") { path.removeLast() }
            return path
        }
        return (NSTemporaryDirectory() as NSString).standardizingPath
    }
}
#endif
