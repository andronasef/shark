import XCTest
@testable import Shark

final class TrashRecoveryTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("trash-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private func make(_ path: String, _ text: String = "x") throws -> URL {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
    private let stop: CollisionHandler = { _ in (.stop, false) }
    private let keepBoth: CollisionHandler = { _ in (.keepBoth, false) }

    func testRecordsSurviveRelaunchAndUnknownItemsHaveNone() throws {
        let file = root.appendingPathComponent("records.json")
        let trashed = try make("Trash/a.txt")
        TrashRecordStore(fileURL: file).add([(root.appendingPathComponent("docs/a.txt"), trashed)])
        let reopened = TrashRecordStore(fileURL: file)
        XCTAssertEqual(reopened.original(forTrashed: trashed)?.path, root.appendingPathComponent("docs/a.txt").path)
        XCTAssertNil(reopened.original(forTrashed: try make("Trash/unknown.txt")))
    }

    func testPruneDropsRecordsOfItemsThatLeftTheTrash() throws {
        let store = TrashRecordStore(fileURL: nil)
        let gone = root.appendingPathComponent("Trash/gone.txt")
        let kept = try make("Trash/kept.txt")
        store.add([(root.appendingPathComponent("o/gone.txt"), gone), (root.appendingPathComponent("o/kept.txt"), kept)])
        store.prune(trashFolder: root.appendingPathComponent("Trash"))
        XCTAssertEqual(store.count, 1)
        // An unreadable Trash must not wipe the records.
        store.prune(trashFolder: root.appendingPathComponent("Nope"))
        XCTAssertEqual(store.count, 1)
    }

    func testRecordIsIgnoredWhenAnotherFileTookTheTrashName() throws {
        let store = TrashRecordStore(fileURL: nil)
        let trashed = try make("Trash/a.txt", "mine")
        store.add([(root.appendingPathComponent("docs/a.txt"), trashed)])
        XCTAssertNotNil(store.original(forTrashed: trashed))
        // Shark's item leaves the Trash (kept alive under another name) and a different file lands on the old name.
        try FileManager.default.moveItem(at: trashed, to: root.appendingPathComponent("Trash/elsewhere.txt"))
        try "someone else's".write(to: trashed, atomically: true, encoding: .utf8)
        XCTAssertNil(store.original(forTrashed: trashed))
        XCTAssertEqual(store.count, 0, "the stale record is dropped")
    }

    func testPutBackRestoresToTheOriginalPlace() async throws {
        let store = TrashRecordStore(fileURL: nil)
        let trashed = try make("Trash/a.txt", "data")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("docs"), withIntermediateDirectories: true)
        store.add([(root.appendingPathComponent("docs/a.txt"), trashed)])
        let result = await FileOperationsService.shared.putBack(items: [trashed], store: store, resolve: stop)
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("docs/a.txt")), "data")
        XCTAssertFalse(FileManager.default.fileExists(atPath: trashed.path))
        XCTAssertEqual(result.restored.count, 1)
        XCTAssertNil(store.original(forTrashed: trashed))
    }

    func testPutBackAsksOnClashAndKeepBothKeepsBoth() async throws {
        let store = TrashRecordStore(fileURL: nil)
        let trashed = try make("Trash/a.txt", "old")
        _ = try make("docs/a.txt", "new")
        store.add([(root.appendingPathComponent("docs/a.txt"), trashed)])
        _ = await FileOperationsService.shared.putBack(items: [trashed], store: store, resolve: keepBoth)
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("docs/a.txt")), "new")
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("docs/a 2.txt")), "old")
    }

    func testStoppedPutBackLeavesTheItemInTheTrashWithItsRecord() async throws {
        let store = TrashRecordStore(fileURL: nil)
        let trashed = try make("Trash/a.txt")
        _ = try make("docs/a.txt")
        store.add([(root.appendingPathComponent("docs/a.txt"), trashed)])
        let result = await FileOperationsService.shared.putBack(items: [trashed], store: store, resolve: stop)
        XCTAssertTrue(FileManager.default.fileExists(atPath: trashed.path))
        XCTAssertNotNil(store.original(forTrashed: trashed))
        XCTAssertTrue(result.restored.isEmpty)
    }

    func testMissingOriginalFolderAndUnrecordedItemsStayPutAndAreReported() async throws {
        let store = TrashRecordStore(fileURL: nil)
        let orphan = try make("Trash/orphan.txt")
        let unknown = try make("Trash/unknown.txt")
        store.add([(root.appendingPathComponent("deleted-folder/orphan.txt"), orphan)])
        let result = await FileOperationsService.shared.putBack(items: [orphan, unknown], store: store, resolve: stop)
        XCTAssertEqual(result.skipped.count, 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: orphan.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: unknown.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("deleted-folder").path))
    }

    func testItemRenamedByTheTrashGetsItsOriginalNameBack() async throws {
        let store = TrashRecordStore(fileURL: nil)
        let trashed = try make("Trash/a 2.txt", "second")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("docs"), withIntermediateDirectories: true)
        store.add([(root.appendingPathComponent("docs/a.txt"), trashed)])
        _ = await FileOperationsService.shared.putBack(items: [trashed], store: store, resolve: stop)
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("docs/a.txt")), "second")
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("docs").path)
        XCTAssertEqual(leftovers, ["a.txt"])
    }

    func testStoppedPutBackOfARenamedItemLeavesItUntouchedInTheTrash() async throws {
        let store = TrashRecordStore(fileURL: nil)
        let trashed = try make("Trash/a 2.txt", "second")
        _ = try make("docs/a.txt", "current")
        store.add([(root.appendingPathComponent("docs/a.txt"), trashed)])
        let result = await FileOperationsService.shared.putBack(items: [trashed], store: store, resolve: stop)
        XCTAssertEqual(try String(contentsOf: trashed), "second")
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("docs/a.txt")), "current")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("docs").path), ["a.txt"], "no staging folder is left in the destination")
        XCTAssertNotNil(store.original(forTrashed: trashed))
        XCTAssertTrue(result.restored.isEmpty)
    }

    func testPutBackOfARenamedItemIsRecordedAsAMoveOutOfTheTrash() async throws {
        let store = TrashRecordStore(fileURL: nil)
        let trashed = try make("Trash/a 2.txt", "second")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("docs"), withIntermediateDirectories: true)
        store.add([(root.appendingPathComponent("docs/a.txt"), trashed)])
        let result = await FileOperationsService.shared.putBack(items: [trashed], store: store, resolve: stop)
        XCTAssertEqual(result.transfer.actions.count, 1)
        guard case .move(let pairs) = result.transfer.actions[0] else { return XCTFail("expected one move") }
        XCTAssertEqual(pairs[0].source.path, trashed.path)
        XCTAssertEqual(pairs[0].destination.lastPathComponent, "a.txt")
        XCTAssertEqual(result.transfer.undoAction(for: .move)?.actionDescription, L10n.text("Put Back"), "not “Undo Move”")
    }

    func testPutBackMergeDropsTheEmptiedTrashFolderInsteadOfTrashingItAgain() async throws {
        let folder = try make("docs/Box/a.txt", "a").deletingLastPathComponent()
        let trashed = try await FileOperationsService.shared.trash(items: [folder])[0].inTrash
        defer { try? FileManager.default.removeItem(at: trashed) }
        _ = try make("docs/Box/b.txt", "b")
        let merge: CollisionHandler = { _ in (.merge, false) }
        let result = await FileOperationsService.shared.putBack(items: [trashed], resolve: merge)
        XCTAssertNil(result.transfer.error)
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("a.txt")), "a")
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("b.txt")), "b")
        XCTAssertFalse(FileManager.default.fileExists(atPath: trashed.path))
        XCTAssertFalse(result.transfer.actions.contains { if case .trash = $0 { true } else { false } })
        XCTAssertNil(TrashRecordStore.shared.original(forTrashed: trashed))
    }

    @MainActor
    func testUndoOfAMoveWhoseSourceIsItsDestinationDoesNotWedgeTheHistory() async throws {
        let file = try make("same.txt")
        let undo = FileUndoService()
        undo.record(.trash(restorations: [(file, file)]))
        try await undo.undo()
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertFalse(undo.canUndo, "the step was consumed")
    }

    func testSharkTrashCreatesARecordThatPutBackUses() async throws {
        let store = TrashRecordStore.shared
        let file = try make("docs/real.txt", "keep")
        let restorations = try await FileOperationsService.shared.trash(items: [file])
        defer { try? FileManager.default.removeItem(at: restorations[0].inTrash) }
        XCTAssertNotNil(store.original(forTrashed: restorations[0].inTrash))
        _ = await FileOperationsService.shared.putBack(items: [restorations[0].inTrash], resolve: stop)
        XCTAssertEqual(try String(contentsOf: file), "keep")
    }

    #if Sparkle
    func testFinderTrashListingParsesOneFileURLPerLine() {
        let urls = TrashFinderListing.parse("file:///Users/a/.Trash/Funds%20Invoice.pdf\nfile:///Volumes/X/.Trashes/501/b.txt\n\nnot a url\n")
        XCTAssertEqual(urls.map(\.path), ["/Users/a/.Trash/Funds Invoice.pdf", "/Volumes/X/.Trashes/501/b.txt"])
        XCTAssertEqual(TrashFinderListing.parse(""), [])
    }
    #endif

    func testUserTrashIsInTheRealHomeFolderNotTheSandboxContainer() {
        XCTAssertEqual(TrashLocation.userTrash.lastPathComponent, ".Trash")
        XCTAssertFalse(TrashLocation.userTrash.path.contains("/Library/Containers/"))
    }

    func testEmptyingDirectlyDeletesEverythingButKeepsTheTrashFolder() async throws {
        _ = try make("Trash/a.txt")
        _ = try make("Trash/.hidden")
        _ = try make("Trash/folder/inner/b.txt")
        let trash = root.appendingPathComponent("Trash")
        let outcome = await TrashEmptier.emptyDirectly(trash)
        XCTAssertEqual(outcome, .done)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: trash.path), [])
    }

    func testEmptyingDirectlyAMissingTrashFailsWithoutClaimingSuccess() async {
        let outcome = await TrashEmptier.emptyDirectly(root.appendingPathComponent("NoTrash"))
        guard case .failed = outcome else { return XCTFail("expected .failed, got \(outcome)") }
    }

    func testPermissionDeniedMatchesPrivacyAndPosixRefusals() {
        XCTAssertTrue(FileSystemService.isPermissionDenied(NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError)))
        let posix = NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM))
        XCTAssertTrue(FileSystemService.isPermissionDenied(NSError(domain: NSCocoaErrorDomain, code: 256, userInfo: [NSUnderlyingErrorKey: posix])))
        XCTAssertFalse(FileSystemService.isPermissionDenied(NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoSuchFileError)))
    }
}
