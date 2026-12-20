import Foundation
import Testing
@testable import Shark

struct ArchiveCompressorTests {
    private func folder() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("shark-compress-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("docs"), withIntermediateDirectories: true)
        try "hello".write(to: dir.appendingPathComponent("docs/a.txt"), atomically: true, encoding: .utf8)
        try "x".write(to: dir.appendingPathComponent("docs/.DS_Store"), atomically: true, encoding: .utf8)
        try "world".write(to: dir.appendingPathComponent("b.txt"), atomically: true, encoding: .utf8)
        return dir
    }

    private func list(_ archive: URL) throws -> [String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/bsdtar")
        process.arguments = ["-tf", archive.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
    }

    @Test(arguments: ArchiveFormat.allCases)
    func everyFormatRoundTripsAndLeavesOutMacFiles(format: ArchiveFormat) async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        var options = CompressionOptions(name: "out")
        options.format = format
        let made = try await ArchiveCompressor.compress([dir.appendingPathComponent("docs"), dir.appendingPathComponent("b.txt")], options: options)
        #expect(made.map(\.lastPathComponent) == ["out.\(format.fileExtension)"])
        let names = try list(made[0])
        #expect(names.contains { $0.hasSuffix("docs/a.txt") })
        #expect(names.contains("b.txt"))
        #expect(!names.contains { $0.contains(".DS_Store") || $0.contains("._") })
    }

    @Test func separateArchivesGetUniqueNames() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data().write(to: dir.appendingPathComponent("b.zip"))
        var options = CompressionOptions(name: "ignored")
        options.separate = true
        let made = try await ArchiveCompressor.compress([dir.appendingPathComponent("docs"), dir.appendingPathComponent("b.txt")], options: options)
        #expect(made.map(\.lastPathComponent) == ["docs.zip", "b 2.zip"])
    }

    @Test func passwordOnlyForZipAndOptionsAreJoined() {
        var options = CompressionOptions(name: "x")
        options.password = "secret"
        options.level = .best
        let zip = ArchiveCompressor.arguments(for: options, output: URL(fileURLWithPath: "/o"), parent: URL(fileURLWithPath: "/p"), names: ["-a"])
        #expect(zip.contains("zip:compression-level=9,zip:encryption=aes256"))
        #expect(zip.contains("--passphrase"))
        #expect(zip.suffix(2) == ["--", "./-a"])
        options.format = .sevenZip
        let sevenZip = ArchiveCompressor.arguments(for: options, output: URL(fileURLWithPath: "/o"), parent: URL(fileURLWithPath: "/p"), names: ["a"])
        #expect(!sevenZip.contains("--passphrase"))
    }
}
