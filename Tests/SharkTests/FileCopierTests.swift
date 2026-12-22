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

    func testFailedCopyLeavesNothingBehind() async throws {
        let root = try makeSource().dir
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("missing copy")
        do { try await FileCopier.copy(root.appendingPathComponent("missing"), to: target, control: nil); XCTFail("no source") } catch {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path).filter { $0.hasPrefix(".shark-copy-") }, [])
    }

    func testSuccessfulCopyLeavesNoScratchFolder() async throws {
        let root = try makeSource().dir
        defer { try? FileManager.default.removeItem(at: root) }
        let src = root.appendingPathComponent("one.txt")
        try "x".write(to: src, atomically: true, encoding: .utf8)
        try await FileCopier.copy(src, to: root.appendingPathComponent("one copy.txt"), control: nil)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path).filter { $0.hasPrefix(".shark-copy-") }, [])
    }

    /// A folder's lock, read-only mode or deny ACL used to land on the copy before its contents, so the copy
    /// failed with "Operation not permitted" and left a hidden folder behind (GitHub #7).
    func testLockedAndReadOnlyBundlesCopyWithTheirProtection() async throws {
        let fm = FileManager.default
        let root = try makeSource().dir
        let out = root.appendingPathComponent("out")
        try fm.createDirectory(at: out, withIntermediateDirectories: true)
        defer {
            for args in [["/usr/bin/chflags", "-R", "nouchg"], ["/bin/chmod", "-RN"], ["/bin/chmod", "-R", "u+rwx"]] {
                _ = try? run(args + [root.path])
            }
            try? fm.removeItem(at: root)
        }
        let locks = [
            ["/usr/bin/chflags", "uchg", "."], ["/usr/bin/chflags", "uchg", "Data"], ["/usr/bin/chflags", "uchg", "Data/disk.img"],
            ["/bin/chmod", "555", "Data"], ["/bin/chmod", "+a", "group:everyone deny delete,add_file", "."],
        ]
        for (index, lock) in locks.enumerated() {
            let bundle = root.appendingPathComponent("vm\(index).utm")
            try fm.createDirectory(at: bundle.appendingPathComponent("Data"), withIntermediateDirectories: true)
            try Data([1, 2, 3]).write(to: bundle.appendingPathComponent("Data/disk.img"))
            let locked = bundle.appendingPathComponent(lock.last!).standardizedFileURL.path
            try run(lock.dropLast() + [locked])
            let copy = out.appendingPathComponent(bundle.lastPathComponent)
            try await FileCopier.copy(bundle, to: copy, control: nil)
            XCTAssertEqual(try Data(contentsOf: copy.appendingPathComponent("Data/disk.img")), Data([1, 2, 3]))
            let copied = copy.appendingPathComponent(lock.last!).standardizedFileURL.path
            var a = stat(), b = stat()
            lstat(locked, &a); lstat(copied, &b)
            XCTAssertEqual(a.st_flags & UInt32(UF_IMMUTABLE), b.st_flags & UInt32(UF_IMMUTABLE), "\(lock)")
            XCTAssertEqual(a.st_mode, b.st_mode, "\(lock)")
            XCTAssertEqual(a.st_mtimespec.tv_sec, b.st_mtimespec.tv_sec, "\(lock)")
            XCTAssertEqual(acl_get_link_np(locked, ACL_TYPE_EXTENDED) != nil, acl_get_link_np(copied, ACL_TYPE_EXTENDED) != nil, "\(lock)")
        }
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: out.path).filter { $0.hasPrefix(".shark-copy-") }, [])
    }

    /// Sockets and pipes hold no data, only a running app's connection point; a virtual machine can leave some behind.
    func testSocketsAndPipesInsideAFolderAreLeftOut() async throws {
        let fm = FileManager.default
        // Short, because a socket path is limited to 104 bytes.
        let root = URL(fileURLWithPath: "/tmp/sk-\(UUID().uuidString.prefix(8))")
        let folder = root.appendingPathComponent("a")
        try fm.createDirectory(at: folder.appendingPathComponent("sub"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try Data([1, 2, 3]).write(to: folder.appendingPathComponent("sub/z.bin"))
        XCTAssertEqual(mkfifo(folder.appendingPathComponent("pipe").path, 0o600), 0)
        XCTAssertEqual(try run(["/usr/bin/python3", "-c", "import socket,sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])",
                                folder.appendingPathComponent("sub/s").path]), 0)

        let target = root.appendingPathComponent("b")
        try await FileCopier.copy(folder, to: target, control: nil)
        XCTAssertEqual(try fm.subpathsOfDirectory(atPath: target.path).sorted(), ["sub", "sub/z.bin"])
        XCTAssertEqual(try Data(contentsOf: target.appendingPathComponent("sub/z.bin")), Data([1, 2, 3]))
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: root.path).sorted(), ["a", "b"])
    }

    func testLockedFileCopiesAndStaysLocked() async throws {
        let (dir, file) = try makeSource()
        let copy = dir.appendingPathComponent("copy.bin")
        defer { _ = try? run(["/usr/bin/chflags", "-R", "nouchg", dir.path]); try? FileManager.default.removeItem(at: dir) }
        try run(["/usr/bin/chflags", "uchg", file.path])
        try await FileCopier.copy(file, to: copy, control: nil)
        var info = stat()
        lstat(copy.path, &info)
        XCTAssertNotEqual(info.st_flags & UInt32(UF_IMMUTABLE), 0)
    }

    @discardableResult
    private func run(_ command: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: command[0])
        process.arguments = Array(command.dropFirst())
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "\(command)")
        return process.terminationStatus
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

@MainActor
final class TransferDetailTests: XCTestCase {
    func testDetailBeforeAndAfterTheTotalIsKnown() {
        let control = TransferControl(title: "t")
        let op = TransferOperation(control: control)
        defer { op.finish() }
        XCTAssertEqual(op.detail, L10n.text("Preparing…"))
        control.addDone(2_000_000); op.snapshot = control.snapshot
        XCTAssertTrue(op.detail.hasPrefix(L10n.format("%@ copied", ByteCountFormatter().string(fromByteCount: 2_000_000))))
        control.addTotal(4_000_000); op.snapshot = control.snapshot
        XCTAssertTrue(op.detail.contains(ByteCountFormatter().string(fromByteCount: 4_000_000)))
    }

    func testUnreadableFileFailsTheCopy() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let folder = root.appendingPathComponent("Project")
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try "ok".write(to: folder.appendingPathComponent("ok.txt"), atomically: true, encoding: .utf8)
        let locked = folder.appendingPathComponent("locked.txt")
        try "secret".write(to: locked, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        defer {
            try? fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: locked.path)
            try? fm.removeItem(at: root)
        }
        let target = root.appendingPathComponent("Project copy")
        do {
            try await FileCopier.copy(folder, to: target, control: nil)
            XCTFail("copying an unreadable file must fail")
        } catch is CancellationError {
            XCTFail("a read failure must not look like a cancel")
        } catch {}
        XCTAssertFalse(fm.fileExists(atPath: target.path))
    }
}
