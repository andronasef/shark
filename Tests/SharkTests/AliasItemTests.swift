import XCTest
@testable import Shark

final class AliasItemTests: XCTestCase {
    func testAliasAndLinkToAFolderResolveToIt() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("alias-\(UUID().uuidString)")
        let folder = dir.appendingPathComponent("Target", isDirectory: true)
        let file = dir.appendingPathComponent("note.txt")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: dir) }

        let alias = try await FileOperationsService.shared.makeLinks(items: [folder], symbolic: false)[0]
        let link = try await FileOperationsService.shared.makeLinks(items: [folder], symbolic: true)[0]
        let fileAlias = try await FileOperationsService.shared.makeLinks(items: [file], symbolic: false)[0]

        for url in [alias, link] {
            let item = FileSystemService.makeItem(url)
            XCTAssertTrue(item.isAlias)
            XCTAssertFalse(item.isNavigableDirectory)
            XCTAssertEqual(item.aliasedFolder?.resolvingSymlinksInPath().path, folder.resolvingSymlinksInPath().path)
        }
        XCTAssertNil(FileSystemService.makeItem(fileAlias).aliasedFolder)
        XCTAssertNil(FileSystemService.makeItem(folder).aliasedFolder)
    }
}
