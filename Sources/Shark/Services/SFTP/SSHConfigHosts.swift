#if Sparkle
import Foundation

/// The `Host` names in `~/.ssh/config`, offered as suggestions. Only names are read: ssh itself resolves
/// every option when it connects, so nothing else in the file is interpreted here.
enum SSHConfigHosts {
    static let maxBytes = 1_000_000

    static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ssh/config")
    }

    /// Alphabetical, each name once. Patterns (`*`, `?`, `!`) are not hosts you can connect to.
    static func hosts(in text: String) -> [String] {
        var names = Set<String>()
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
            guard trimmed.lowercased().hasPrefix("host") else { continue }
            // "Host a b", "Host=a" and "Host = a" are all accepted by ssh.
            var rest = trimmed.dropFirst(4)
            guard let first = rest.first, first == " " || first == "\t" || first == "=" else { continue }
            rest = rest.drop(while: { $0 == " " || $0 == "\t" || $0 == "=" })
            for name in rest.split(whereSeparator: { $0 == " " || $0 == "\t" }) {
                if name.hasPrefix("#") { break }
                if !name.contains(where: { "*?!".contains($0) }) { names.insert(String(name)) }
            }
        }
        return names.sorted()
    }

    /// An unreadable or missing file is just "no suggestions".
    static func load(from url: URL = defaultURL) -> [String] {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: maxBytes), let text = String(data: data, encoding: .utf8) else { return [] }
        return hosts(in: text)
    }
}
#endif
