#if Sparkle
import Foundation

/// Turns the output of sftp's `ls -la` into file items. Pure: no I/O, so it is unit tested on captured text.
/// Server text is data only: a name is the last path component, never followed or run.
enum LsParser {
    static func parse(_ output: String, in directory: SFTPLocation, showHidden: Bool, now: Date = .now) -> [FileItem] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        var items: [FileItem] = []
        for line in output.split(whereSeparator: \.isNewline) {
            guard !line.hasPrefix("sftp>"), let entry = Entry(line: line) else { continue }
            let isHidden = entry.name.hasPrefix(".")
            if isHidden, !showHidden { continue }
            // Links show as links; whether one leads to a folder is asked of the server when it is opened.
            let isSymlink = entry.kind == "l"
            let modified = entry.date(now: now, calendar: calendar) ?? .distantPast
            items.append(FileItem(
                url: directory.appending(entry.name).url,
                name: entry.name,
                isDirectory: entry.kind == "d",
                isHidden: isHidden,
                isSymlink: isSymlink,
                isExecutable: entry.kind != "d" && !isSymlink && entry.permissions & 0o111 != 0,
                fileSize: entry.size,
                dateModified: modified,
                dateCreated: modified,
                posixPermissions: entry.permissions,
                ownerName: entry.owner,
                groupName: entry.group
            ))
        }
        return items
    }

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// One `ls -la` line: perms, link count, owner, group, size, month, day, time or year, then the name.
    struct Entry {
        let kind: Character
        let permissions: Int
        let owner: String
        let group: String
        let size: Int64
        let month: Substring
        let day: Substring
        let timeOrYear: Substring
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
            guard let (kind, permissions) = Self.permissions(fields[0]) else { return nil }
            // The name keeps its inner spaces; only the single separator after the date goes.
            var name = String(rest.dropFirst())
            if kind == "l", let arrow = name.range(of: " -> ") { name = String(name[..<arrow.lowerBound]) }
            // sftp can print the listed folder in front of the name.
            if let slash = name.lastIndex(of: "/") { name = String(name[name.index(after: slash)...]) }
            guard !name.isEmpty, name != ".", name != ".." else { return nil }
            self.kind = kind
            self.permissions = permissions
            owner = String(fields[2])
            group = String(fields[3])
            size = Int64(fields[4]) ?? 0
            month = fields[5]
            day = fields[6]
            timeOrYear = fields[7]
            self.name = name
        }

        /// "drwxr-x---" gives ("d", 0o750); anything that is not a permissions field gives nil.
        private static func permissions(_ field: Substring) -> (Character, Int)? {
            let chars = Array(field)
            guard chars.count == 10, "-dlcbsp".contains(chars[0]) else { return nil }
            var bits = 0
            for (i, c) in chars.dropFirst().enumerated() {
                switch (i % 3, c) {
                case (0, "r"), (1, "w"), (2, "x"), (2, "s"), (2, "t"): bits |= 1 << (8 - i)
                case (_, "-"), (2, "S"), (2, "T"): break
                default: return nil
                }
            }
            return (chars[0], bits)
        }

        /// The modified time. A time of day means "within about six months": the year is the current one,
        /// or the previous one when that would put the date in the future. A year means midnight.
        func date(now: Date, calendar: Calendar) -> Date? {
            guard let m = LsParser.months.firstIndex(of: String(month)), let d = Int(day) else { return nil }
            if let colon = timeOrYear.firstIndex(of: ":") {
                guard let hour = Int(timeOrYear[..<colon]), let minute = Int(timeOrYear[timeOrYear.index(after: colon)...]) else { return nil }
                let year = calendar.component(.year, from: now)
                func build(_ y: Int) -> Date? {
                    calendar.date(from: DateComponents(year: y, month: m + 1, day: d, hour: hour, minute: minute))
                }
                guard let thisYear = build(year) else { return nil }
                return thisYear > now.addingTimeInterval(86_400) ? build(year - 1) : thisYear
            }
            guard let year = Int(timeOrYear) else { return nil }
            return calendar.date(from: DateComponents(year: year, month: m + 1, day: d))
        }
    }
}
#endif
