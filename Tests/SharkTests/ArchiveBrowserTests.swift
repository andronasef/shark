import Foundation
import Testing
@testable import Shark

struct ArchiveBrowserTests {
    private let fm = FileManager.default

    /// A scratch folder holding photos/a.txt, photos/deep/b.txt and readme.txt, and `name` built from them.
    private func makeArchive(_ name: String, password: String? = nil) throws -> (root: URL, archive: URL) {
        let root = fm.temporaryDirectory.appendingPathComponent("shark_browse_\(UUID().uuidString)")
        let src = root.appendingPathComponent("src")
        try fm.createDirectory(at: src.appendingPathComponent("photos/deep"), withIntermediateDirectories: true)
        try "a".write(to: src.appendingPathComponent("photos/a.txt"), atomically: true, encoding: .utf8)
        try "b".write(to: src.appendingPathComponent("photos/deep/b.txt"), atomically: true, encoding: .utf8)
        try "readme".write(to: src.appendingPathComponent("readme.txt"), atomically: true, encoding: .utf8)
        let archive = root.appendingPathComponent(name)
        var args = ["-c", "-f", archive.path] + ArchiveFormat.of(archive)!.formatArguments
        if let password { args += ["--options", "zip:encryption=aes256", "--passphrase", password] }
        let process = try Process.run(URL(fileURLWithPath: "/usr/bin/bsdtar"), arguments: args + ["-C", src.path, "photos", "readme.txt"])
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        return (root, archive)
    }

    @Test func parseAddsImpliedFoldersAndReadsSizes() {
        let names = "photos/deep/b.txt\nreadme.txt\n"
        let verbose = "-rw-r--r--  0 501    20          1 Dec 19 23:08 photos/deep/b.txt\n-rw-r--r--  0 501    20     123456 Mar  2  2020 readme.txt\n"
        let entries = ArchiveBrowser.parse(names: names, verbose: verbose)
        #expect(entries.map(\.path) == ["photos", "photos/deep", "photos/deep/b.txt", "readme.txt"])
        #expect(entries[0].isDirectory && entries[1].isDirectory && !entries[2].isDirectory)
        #expect(entries[3].size == 123456)
        #expect(Calendar.current.component(.year, from: entries[3].modified!) == 2020)
        #expect(ArchiveBrowser.children(of: "", in: entries).map(\.name) == ["photos", "readme.txt"])
        #expect(ArchiveBrowser.children(of: "photos", in: entries).map(\.name) == ["deep"])
    }

    @Test func extractsOnlyTheDraggedFileOrFolder() async throws {
        let (root, archive) = try makeArchive("t.zip")
        defer { try? fm.removeItem(at: root) }
        let entries = try await ArchiveBrowser.list(archive)
        let out = root.appendingPathComponent("out")
        try fm.createDirectory(at: out, withIntermediateDirectories: true)

        let deep = try #require(entries.first { $0.path == "photos/deep" })
        let landed = try await ArchiveBrowser.extract([deep], from: archive, into: out)
        #expect(landed.map(\.path) == [out.appendingPathComponent("deep").path])
        #expect(try String(contentsOf: out.appendingPathComponent("deep/b.txt"), encoding: .utf8) == "b")
        #expect(try fm.contentsOfDirectory(atPath: out.path) == ["deep"])

        let file = try #require(entries.first { $0.path == "photos/a.txt" })
        let again = try await ArchiveBrowser.extract([file], from: archive, into: out)
        #expect(again == [out.appendingPathComponent("a.txt")])
        let twice = try await ArchiveBrowser.extract([file], from: archive, into: out)
        #expect(twice == [out.appendingPathComponent("a 2.txt")])
    }

    @Test func dragHandsOverJustTheDraggedItemsAsFiles() async throws {
        let (root, archive) = try makeArchive("d.zip", password: "pw")
        defer { try? fm.removeItem(at: root) }
        let entries = try await ArchiveBrowser.list(archive, password: "pw")
        let deep = try #require(entries.first { $0.path == "photos/deep" })
        let a = try #require(entries.first { $0.path == "photos/a.txt" })
        #expect(throws: ArchiveError.needsPassword("d.zip")) { try ArchiveBrowser.extractForDrag([a], from: archive) }
        let urls = try ArchiveBrowser.extractForDrag([deep, a], from: archive, password: "pw")
        defer { urls.forEach { try? fm.removeItem(at: $0.deletingLastPathComponent().deletingLastPathComponent()) } }
        #expect(urls.map(\.lastPathComponent) == ["deep", "a.txt"])
        #expect(try String(contentsOf: urls[0].appendingPathComponent("b.txt"), encoding: .utf8) == "b")
        #expect(try fm.contentsOfDirectory(atPath: urls[0].deletingLastPathComponent().path).sorted() == ["a.txt", "deep"])
    }

    @Test(arguments: ["e.zip", "e.7z", "e.tar.gz", "e.tar.xz"])
    func rewriteRemovesAndAdds(_ name: String) async throws {
        let (root, archive) = try makeArchive(name)
        defer { try? fm.removeItem(at: root) }
        let added = root.appendingPathComponent("new.txt")
        try "new".write(to: added, atomically: true, encoding: .utf8)
        try await ArchiveBrowser.rewrite(archive, removing: ["photos/deep", "readme.txt"], adding: [added], into: "photos")
        let paths = Set(try await ArchiveBrowser.list(archive).map(\.path))
        #expect(paths == ["photos", "photos/a.txt", "photos/new.txt"])
    }

    @Test func rewriteKeepsThePassword() async throws {
        let (root, archive) = try makeArchive("locked.zip", password: "pw")
        defer { try? fm.removeItem(at: root) }
        await #expect(throws: ArchiveError.needsPassword("locked.zip")) { try await ArchiveBrowser.rewrite(archive, removing: ["readme.txt"]) }
        try await ArchiveBrowser.rewrite(archive, password: "pw", removing: ["readme.txt"])
        let entries = try await ArchiveBrowser.list(archive)
        #expect(!entries.contains { $0.path == "readme.txt" })
        let out = root.appendingPathComponent("out")
        try fm.createDirectory(at: out, withIntermediateDirectories: true)
        let a = try #require(entries.first { $0.path == "photos/a.txt" })
        await #expect(throws: ArchiveError.needsPassword("locked.zip")) { try await ArchiveBrowser.extract([a], from: archive, into: out) }
        _ = try await ArchiveBrowser.extract([a], from: archive, password: "pw", into: out)
        #expect(try String(contentsOf: out.appendingPathComponent("a.txt"), encoding: .utf8) == "a")
    }

    /// A zip of `files` (name → contents) built straight with bsdtar.
    private func makeZip(_ files: [String: String], rename: [String] = []) throws -> (root: URL, archive: URL) {
        let root = fm.temporaryDirectory.appendingPathComponent("shark_browse_\(UUID().uuidString)")
        let src = root.appendingPathComponent("src")
        try fm.createDirectory(at: src, withIntermediateDirectories: true)
        for (name, text) in files { try text.write(to: src.appendingPathComponent(name), atomically: true, encoding: .utf8) }
        let archive = root.appendingPathComponent("x.zip")
        let process = try Process.run(URL(fileURLWithPath: "/usr/bin/bsdtar"),
                                      arguments: ["-c", "-f", archive.path, "--format", "zip"] + rename + ["-C", src.path, "--"]
                                        + files.keys.sorted().map { "./" + $0 })
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        return (root, archive)
    }

    @Test func bracketsInANameAreNotAPattern() async throws {
        let (root, archive) = try makeZip(["report[1].txt": "bracket", "report1.txt": "plain"])
        defer { try? fm.removeItem(at: root) }
        let entries = try await ArchiveBrowser.list(archive)
        let bracket = try #require(entries.first { $0.name == "report[1].txt" })
        let out = root.appendingPathComponent("out")
        try fm.createDirectory(at: out, withIntermediateDirectories: true)
        let landed = try await ArchiveBrowser.extract([bracket], from: archive, into: out)
        #expect(try String(contentsOf: landed[0], encoding: .utf8) == "bracket")
        let dragged = try ArchiveBrowser.extractForDrag([bracket], from: archive)
        #expect(try String(contentsOf: dragged[0], encoding: .utf8) == "bracket")
    }

    @Test func editingKeepsNamesThatLookLikeOptions() async throws {
        let (root, archive) = try makeZip(["@inner": "at", "-Cdir": "dash", "gone.txt": "x"])
        defer { try? fm.removeItem(at: root) }
        try await ArchiveBrowser.rewrite(archive, removing: ["gone.txt"])
        #expect(Set(try await ArchiveBrowser.list(archive).map(\.path)) == ["@inner", "-Cdir"])
    }

    @Test func editingRefusesNamesThatDifferOnlyInCase() async throws {
        // Built from two different files renamed inside the archive, since this disk can't hold both names.
        let (root, archive) = try makeZip(["one": "1", "two": "2"], rename: ["-s", ",^\\./one$,README,", "-s", ",^\\./two$,readme,"])
        defer { try? fm.removeItem(at: root) }
        #expect(Set(try await ArchiveBrowser.list(archive).map(\.path)) == ["README", "readme"])
        await #expect(throws: ArchiveError.self) { try await ArchiveBrowser.rewrite(archive, removing: ["README"]) }
        #expect(Set(try await ArchiveBrowser.list(archive).map(\.path)) == ["README", "readme"])
    }

    @Test func extractsCharacterEscapingIsOnlyForPatterns() {
        #expect(ArchiveExtractor.memberPattern("a[1]*?.txt") == "a\\[1]\\*\\?.txt")
        #expect(ArchiveExtractor.createOperands(["a", "@b"]) == ["-s", ",^\\./,,", "--", "a", "./@b"])
        #expect(ArchiveExtractor.createOperands(["a"]) == ["--", "a"])
    }

    @Test func staleDragLeftoversAreRemovedAtLaunch() throws {
        let old = ArchiveBrowser.tempItemsFolder.appendingPathComponent("test-\(UUID().uuidString)")
        try fm.createDirectory(at: old, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: old) }
        ArchiveBrowser.removeStaleTempItems(now: Date().addingTimeInterval(2 * 86_400))
        #expect(!fm.fileExists(atPath: old.path))
    }

    @Test func aCancelledDragExtractionLeavesNothingBehind() async throws {
        let (root, archive) = try makeArchive("c.zip")
        defer { try? fm.removeItem(at: root) }
        let entry = try #require(try await ArchiveBrowser.list(archive).first { $0.path == "readme.txt" })
        var filled: URL?
        #expect(throws: CancellationError.self) {
            try ArchiveBrowser.extractForDrag([entry], from: archive) { _, folder in filled = folder; return false }
        }
        let base = try #require(filled).deletingLastPathComponent()
        #expect(!fm.fileExists(atPath: base.path))
    }
}
