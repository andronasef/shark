#if Sparkle
import XCTest
@testable import Shark

final class LsParserTests: XCTestCase {
    private let dir = SFTPLocation(server: SFTPServer(user: "alice", host: "example.com", port: nil), path: "/srv")
    /// 1 June 2026, 12:00 in the current time zone.
    private var now: Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 12))!
    }

    private func parse(_ text: String, hidden: Bool = true, now: Date? = nil) -> [FileItem] {
        LsParser.parse(text, in: dir, showHidden: hidden, now: now ?? self.now)
    }

    private func components(_ date: Date) -> DateComponents {
        Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute], from: date)
    }

    private let capture = """
    sftp> ls -la "/srv"
    drwxr-xr-x    5 alice    staff         160 May 30 09:15 .
    drwxr-xr-x   20 root     wheel         640 Jan  5  2023 ..
    -rw-r--r--    1 alice    staff        1234 May 30 09:15 notes.txt
    drwxr-x---    2 alice    staff          64 Apr  2 18:00 my  folder
    lrwxr-xr-x    1 alice    staff           9 Mar 10 08:30 latest
    -rwxr-xr-x    1 alice    staff       20480 Jan  5  2023 tool.sh
    -rw-r--r--    1 alice    staff           3 Feb  1 10:00 ünï café.txt
    -rw-------    1 alice    staff           0 May 30 09:15 .secret
    """

    func testParsesACapturedListing() {
        let items = parse(capture)
        XCTAssertEqual(items.map(\.name), ["notes.txt", "my  folder", "latest", "tool.sh", "ünï café.txt", ".secret"])
        let notes = items[0]
        XCTAssertEqual(notes.fileSize, 1234)
        XCTAssertEqual(notes.ownerName, "alice")
        XCTAssertEqual(notes.groupName, "staff")
        XCTAssertFalse(notes.isDirectory)
        XCTAssertEqual(notes.url, dir.appending("notes.txt").url)
        XCTAssertTrue(items[1].isDirectory)
        XCTAssertEqual(items[1].url, dir.appending("my  folder").url, "inner spaces are kept")
    }

    func testSymlinksKeepTheirNameAndAreNotFolders() {
        let link = parse(capture)[2]
        XCTAssertEqual(link.name, "latest")
        XCTAssertTrue(link.isSymlink)
        XCTAssertFalse(link.isDirectory)
        XCTAssertFalse(link.isExecutable)
        let withTarget = parse("lrwxrwxrwx 1 a b 4 Jun 1 10:00 up -> /var/www/some thing")
        XCTAssertEqual(withTarget.map(\.name), ["up"])
    }

    func testDotEntriesAndEchoLinesAreSkippedAndHiddenFilesFollowTheSetting() {
        XCTAssertFalse(parse(capture).contains { $0.name == "." || $0.name == ".." })
        XCTAssertEqual(parse(capture, hidden: false).map(\.name), ["notes.txt", "my  folder", "latest", "tool.sh", "ünï café.txt"])
        XCTAssertTrue(parse(capture).last?.isHidden == true)
    }

    func testShortAndNonListingLinesAreSkipped() {
        XCTAssertTrue(parse("Can't ls: \"/nope\" not found\nsftp> ls -la\n-rw-r--r-- 1 a b 3 Jan 1 notes\n\n").isEmpty)
    }

    func testPermissionsAndExecutableBit() {
        let items = parse(capture)
        XCTAssertEqual(items[1].posixPermissions, 0o750)
        XCTAssertEqual(items[0].posixPermissions, 0o644)
        XCTAssertTrue(items.first { $0.name == "tool.sh" }!.isExecutable)
        XCTAssertFalse(items[0].isExecutable)
        XCTAssertFalse(items[1].isExecutable, "folders are never executables")
    }

    func testDatesWithAYear() {
        let tool = parse(capture).first { $0.name == "tool.sh" }!
        let c = components(tool.dateModified)
        XCTAssertEqual([c.year, c.month, c.day, c.hour, c.minute], [2023, 1, 5, 0, 0])
        let spaced = parse("-rw-r--r-- 1 a b 3 Jan  5  2023 x")[0]
        XCTAssertEqual(components(spaced.dateModified).year, 2023)
    }

    func testTimeOfDayInfersTheYear() {
        let notes = parse(capture)[0]
        let c = components(notes.dateModified)
        XCTAssertEqual([c.year, c.month, c.day, c.hour, c.minute], [2026, 5, 30, 9, 15])
        // 1 Jan 2026: a "Dec 31 23:59" file was written the year before.
        let newYear = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 0, minute: 30))!
        let december = parse("-rw-r--r-- 1 a b 3 Dec 31 23:59 x", now: newYear)[0]
        XCTAssertEqual(components(december.dateModified).year, 2025)
        // A date a few hours ahead (clock skew) is still this year.
        let skew = parse("-rw-r--r-- 1 a b 3 Jun  1 14:00 x")[0]
        XCTAssertEqual(components(skew.dateModified).year, 2026)
    }

    func testAnUnparseableDateKeepsTheEntry() {
        let items = parse("-rw-r--r-- 1 a b 3 Foo 99 12:00 odd.txt")
        XCTAssertEqual(items.map(\.name), ["odd.txt"])
        XCTAssertEqual(items[0].dateModified, .distantPast)
    }

    func testAFolderPrefixInFrontOfTheNameIsDropped() {
        XCTAssertEqual(parse("-rw-r--r-- 1 a b 3 Jun  1 10:00 /srv/a.txt").map(\.name), ["a.txt"])
    }
}
#endif
