#if Sparkle
import Foundation

/// Turns the output of sftp's `ls -la` into file items. Pure: no I/O, so it is unit tested on captured text.
enum LsParser {
    static func parse(_ output: String, in directory: SFTPLocation, showHidden: Bool, now: Date = .now) -> [FileItem] {
        var items: [FileItem] = []
        for line in output.split(whereSeparator: \.isNewline) {
            guard !line.hasPrefix("sftp>"), let entry = Entry(line: line) else { continue }
            guard entry.kind == "-" || entry.kind == "d" else { continue }
            let isHidden = entry.name.hasPrefix(".")
            if isHidden, !showHidden { continue }
            items.append(FileItem(
                url: directory.appending(entry.name).url,
                name: entry.name,
                isDirectory: entry.kind == "d",
                isHidden: isHidden,
                fileSize: entry.size,
                ownerName: entry.owner,
                groupName: entry.group
            ))
        }
        return items
    }

    /// One `ls -la` line: perms, link count, owner, group, size, month, day, time or year, then the name.
    struct Entry {
        let kind: Character
        let owner: String
        let group: String
        let size: Int64
        let name: String

        init?(line: Substring) {
            var rest = line
            var fields: [Substring] = []
            while fields.count < 8 {
                rest = rest.drop(while: \.isWhitespace)
                guard !rest.isEmpty else { return nil }
                let end = rest.firstIndex(where: \.isWhitespace) ?? rest.endIndex
                fields.append(rest[..<end])
                rest = rest[end...]
            }
            // The name keeps its inner spaces; only the single separator after the date goes.
            var name = String(rest.dropFirst())
            // sftp can print the listed folder in front of the name.
            if let slash = name.lastIndex(of: "/") { name = String(name[name.index(after: slash)...]) }
            guard let kind = fields[0].first, fields[0].count == 10, !name.isEmpty, name != ".", name != ".." else { return nil }
            self.kind = kind
            owner = String(fields[2])
            group = String(fields[3])
            size = Int64(fields[4]) ?? 0
            self.name = name
        }
    }
}
#endif
