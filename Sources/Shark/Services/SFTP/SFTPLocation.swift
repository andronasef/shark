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

    /// Port 22 and no port are one server: the URL drops 22, so both must compare and hash alike.
    static func == (a: SFTPServer, b: SFTPServer) -> Bool {
        a.user == b.user && a.host == b.host && a.effectivePort == b.effectivePort
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(user)
        hasher.combine(host)
        hasher.combine(effectivePort)
    }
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

    /// Only a host and user Connect to Server would accept: anything else (an IPv6 literal, a leading "-")
    /// could not be turned back into this URL, or would reach ssh as an option.
    init?(url: URL) {
        guard url.scheme?.lowercased() == "sftp", let host = url.host, SFTPAddress.isValidHost(host),
              url.user.map(SFTPAddress.isValidUser) ?? true else { return nil }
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
        // Never a file URL: the same path on this Mac is a different item. A host URLComponents refuses
        // gets the reserved `.invalid` name, which no server answers to.
        return parts.url ?? URL(string: "sftp://host.invalid")!
    }

    /// The folder above, nil at "/" and at the unresolved home (navigation resolves home before going up).
    var parent: SFTPLocation? {
        guard path != "/", !path.isEmpty else { return nil }
        return SFTPLocation(server: server, path: (path as NSString).deletingLastPathComponent)
    }

    func appending(_ name: String) -> SFTPLocation {
        SFTPLocation(server: server, path: path == "/" ? "/" + name : path + "/" + name)
    }

    /// A fresh hidden name beside this item, where an upload lands until it is whole.
    var partialSibling: SFTPLocation? { parent?.appending(".\(UUID().uuidString.prefix(8)).shark-partial") }

    /// "/" down to this folder, inclusive. The home location has no known path and is its own chain.
    var ancestors: [SFTPLocation] {
        guard !path.isEmpty else { return [self] }
        var chain = [SFTPLocation(server: server, path: "/")]
        for component in path.split(separator: "/") { chain.append(chain[chain.count - 1].appending(String(component))) }
        return chain
    }

    /// `user@host:/path` for tooltips and the path field, with `:port` only when it is not 22.
    /// The home location reads `user@host:~`.
    var displayPath: String {
        let port = server.effectivePort == 22 ? "" : ":\(server.effectivePort)"
        return "\(server.destination)\(port):\(path.isEmpty ? "~" : path)"
    }

    /// `folder — host` for the tab and window; just the host at the server root or home.
    var title: String {
        let name = (path as NSString).lastPathComponent
        return path.isEmpty || path == "/" ? server.displayName : L10n.format("%@ — %@", name, server.displayName)
    }

    private static func normalized(_ path: String) -> String {
        // A server path is absolute; a relative one would make no URL.
        var path = path.isEmpty || path.hasPrefix("/") ? path : "/" + path
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path
    }
}

/// Parses what the user types in Connect to Server for SFTP: `sftp://[user[:password]@]host[:port][/path]`,
/// `user@host`, or a bare ssh-config alias. Pure, no I/O. A password is dropped, never stored.
enum SFTPAddress {
    enum Failure: Error, Equatable {
        case empty, invalid, badPort
        var message: String {
            switch self {
            case .empty: L10n.text("Enter a server address.")
            case .invalid: L10n.text("That SFTP address isn’t valid. Use sftp://user@host/folder or user@host.")
            case .badPort: L10n.text("The port must be a number from 1 to 65535.")
            }
        }
    }

    struct Parsed: Equatable {
        var server: SFTPServer
        /// nil when the address names no folder: the user's home.
        var path: String?
        var droppedPassword: Bool
    }

    static func parse(_ input: String) -> Result<Parsed, Failure> {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .failure(.empty) }
        if text.lowercased().hasPrefix("sftp://") { return parseURL(String(text.dropFirst("sftp://".count))) }
        // Without a scheme there is no port or path: a colon or slash means this is some other address.
        guard !text.contains(where: { $0 == ":" || $0 == "/" }) else { return .failure(.invalid) }
        if let at = text.lastIndex(of: "@") {
            let user = String(text[..<at]), host = String(text[text.index(after: at)...])
            guard isValidUser(user), isValidHost(host) else { return .failure(.invalid) }
            return .success(Parsed(server: SFTPServer(user: user, host: host, port: nil), path: nil, droppedPassword: false))
        }
        guard isValidAlias(text) else { return .failure(.invalid) }
        return .success(Parsed(server: SFTPServer(user: nil, host: text, port: nil), path: nil, droppedPassword: false))
    }

    /// `rest` is everything after `sftp://`.
    private static func parseURL(_ rest: String) -> Result<Parsed, Failure> {
        let slash = rest.firstIndex(of: "/") ?? rest.endIndex
        let authority = rest[..<slash]
        let rawPath = String(rest[slash...])
        var user: String?
        var dropped = false
        var hostPort = authority
        if let at = authority.lastIndex(of: "@") {
            let info = authority[..<at]
            hostPort = authority[authority.index(after: at)...]
            if let colon = info.firstIndex(of: ":") {
                dropped = colon != info.index(before: info.endIndex)
                user = String(info[..<colon])
            } else {
                user = String(info)
            }
            guard let name = user, isValidUser(name) else { return .failure(.invalid) }
        }
        var host = String(hostPort)
        var port: Int?
        if let colon = hostPort.lastIndex(of: ":") {
            host = String(hostPort[..<colon])
            guard let number = Int(hostPort[hostPort.index(after: colon)...]), (1...65535).contains(number) else {
                return .failure(.badPort)
            }
            port = number
        }
        guard isValidHost(host) else { return .failure(.invalid) }
        let path = rawPath.removingPercentEncoding ?? rawPath
        guard !path.contains(where: { $0.isNewline || $0.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) } }) else {
            return .failure(.invalid)
        }
        return .success(Parsed(server: SFTPServer(user: user, host: host, port: port),
                               path: path.isEmpty ? nil : path, droppedPassword: dropped))
    }

    /// Anything starting with "-" would be read by ssh as an option.
    private static func isClean(_ text: String) -> Bool {
        !text.isEmpty && !text.hasPrefix("-") && !text.contains {
            $0.isWhitespace || $0.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
        }
    }

    static func isValidUser(_ user: String) -> Bool {
        isClean(user) && !user.contains("@") && !user.contains(":") && !user.contains("/")
    }

    static func isValidHost(_ host: String) -> Bool {
        isClean(host) && !host.contains(where: { "@:/[]".contains($0) })
    }

    private static func isValidAlias(_ alias: String) -> Bool {
        isClean(alias) && alias.unicodeScalars.allSatisfy { $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0) || ".-_".unicodeScalars.contains($0)) }
    }
}

/// What the user types in ⌘L on a server folder. Pure, no I/O: the caller looks up the home folder (`home`),
/// because `~` means the server's home and only the server knows where that is.
enum RemotePathInput {
    /// Whether `resolve` needs the server's home folder to answer.
    static func needsHome(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text == "~" || text.hasPrefix("~/") || text.contains(":~")
    }

    /// An `sftp://` address, `[user@]host[:port]:/path`, an absolute path, `~`, `~/sub` or a path relative to
    /// `current`. Nil for anything else, and for text with a control character (newline, NUL…): that text
    /// never reaches an sftp batch. Addresses go through `SFTPAddress`, so a host starting with "-" is refused.
    static func resolve(_ input: String, from current: SFTPLocation, home: String? = nil) -> SFTPLocation? {
        // Checked before trimming, so a trailing newline is refused rather than silently dropped.
        guard !input.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return nil }
        let text = input.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }

        if text.lowercased().hasPrefix("sftp://") {
            guard case .success(let parsed) = SFTPAddress.parse(text) else { return nil }
            return SFTPLocation(server: parsed.server, path: parsed.path ?? "")
        }
        switch splitAddress(text) {
        case .invalid: return nil
        case .address(let server, let path):
            // Another server's home is not known here: `~` is its home location, `~/sub` cannot be placed.
            return place(path, on: server, cwd: nil, home: server == current.server ? home : nil)
        case .notAddress: break
        }
        return place(text, on: current.server, cwd: current.path.isEmpty ? home : current.path, home: home)
    }

    /// `user@host:/path`, `host:/path` and `user@host:2222:/path` (what `displayPath` shows) split into server and path.
    private enum Split { case notAddress, invalid, address(SFTPServer, String) }

    private static func splitAddress(_ text: String) -> Split {
        guard !text.hasPrefix("/"), !text.hasPrefix("~"), let colon = text.firstIndex(of: ":") else { return .notAddress }
        var authority = String(text[..<colon])
        var path = String(text[text.index(after: colon)...])
        var port = ""
        // `host:2222:/path`: a number between the host and the path is the port.
        if let second = path.firstIndex(of: ":"), path[..<second].allSatisfy(\.isNumber), !path[..<second].isEmpty {
            port = ":" + path[..<second]
            path = String(path[path.index(after: second)...])
        }
        // Text with a colon but no path after it is just a relative name.
        guard path.hasPrefix("/") || path.hasPrefix("~") else { return .notAddress }
        authority += port
        guard case .success(let parsed) = SFTPAddress.parse("sftp://" + authority) else { return .invalid }
        return .address(parsed.server, path)
    }

    private static func place(_ path: String, on server: SFTPServer, cwd: String?, home: String?) -> SFTPLocation? {
        var base: String
        var rest = path
        if path.hasPrefix("/") {
            base = "/"
        } else if path == "~" || path.hasPrefix("~/") {
            guard let home else { return path == "~" ? SFTPLocation(server: server, path: "") : nil }
            base = home
            rest = String(path.dropFirst(1))
        } else if let cwd {
            base = cwd
        } else {
            return nil
        }
        var parts = base.split(separator: "/").map(String.init)
        for part in rest.split(separator: "/") {
            switch part {
            case ".": continue
            case "..": if !parts.isEmpty { parts.removeLast() }
            default: parts.append(String(part))
            }
        }
        return SFTPLocation(server: server, path: "/" + parts.joined(separator: "/"))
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
