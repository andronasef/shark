import XCTest
@testable import Shark

final class FileCopierTests: XCTestCase {
    private func makeSource() throws -> (dir: URL, file: URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("copier-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("big.bin")
        try Data(repeating: 7, count: 3_000_000).write(to: file)
        return (dir, file)
    }

    func testCopyCountsAllBytes() async throws {
        let (dir, file) = try makeSource()
        defer { try? FileManager.default.removeItem(at: dir) }
        let control = TransferControl(title: "t")
        control.addTotal(FileCopier.totalSize(of: [file]))
        let target = dir.appendingPathComponent("copy.bin")
        try await FileCopier.copy(file, to: target, control: control)
        XCTAssertEqual(control.snapshot.done, 3_000_000)
        XCTAssertEqual(control.snapshot.fraction, 1, accuracy: 0.001)
        XCTAssertEqual(try Data(contentsOf: target).count, 3_000_000)
    }

    func testCancelledCopyLeavesNoPartialAndKeepsSource() async throws {
        let (dir, file) = try makeSource()
        defer { try? FileManager.default.removeItem(at: dir) }
        let control = TransferControl(title: "t")
        control.cancel()
        let target = dir.appendingPathComponent("copy.bin")
        do { try await FileCopier.copy(file, to: target, control: control); XCTFail("should cancel") } catch is CancellationError {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testPausedCopyWaitsUntilResumed() async throws {
        let (dir, file) = try makeSource()
        defer { try? FileManager.default.removeItem(at: dir) }
        let control = TransferControl(title: "t")
        control.setPaused(true)
        let target = dir.appendingPathComponent("copy.bin")
        let task = Task { try await FileCopier.copy(file, to: target, control: control) }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        control.setPaused(false)
        try await task.value
        XCTAssertTrue(FileManager.default.fileExists(atPath: target.path))
    }

    func testExistingTargetIsNeverOverwritten() async throws {
        let (dir, file) = try makeSource()
        defer { try? FileManager.default.removeItem(at: dir) }
        let target = dir.appendingPathComponent("keep.bin")
        try Data([1]).write(to: target)
        do { try await FileCopier.copy(file, to: target, control: nil); XCTFail("should fail") } catch {}
        XCTAssertEqual(try Data(contentsOf: target), Data([1]))
    }
}
