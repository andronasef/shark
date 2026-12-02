import Foundation
import Testing
@testable import Shark

private actor DirectoryReads {
    private var pending: [Bool: CheckedContinuation<[FileItem], any Error>] = [:]
    func read(hidden: Bool) async throws -> [FileItem] {
        try await withCheckedThrowingContinuation { pending[hidden] = $0 }
    }
    func hasRead(hidden: Bool) -> Bool { pending[hidden] != nil }
    func finish(hidden: Bool, items: [FileItem]) { pending.removeValue(forKey: hidden)?.resume(returning: items) }
}

@MainActor
struct DirectoryRefreshTests {
    @Test(.timeLimit(.minutes(1))) func newestSameFolderRequestWins() async {
        let reads = DirectoryReads()
        let nav = NavigationState(initialURL: URL(fileURLWithPath: "/tmp"), readDirectory: { _, hidden in
            try await reads.read(hidden: hidden)
        })
        let first = Task { await nav.reloadCurrentDirectory() }
        while !(await reads.hasRead(hidden: false)) { await Task.yield() }
        nav.showHiddenFiles = true
        while !(await reads.hasRead(hidden: true)) { await Task.yield() }
        let latest = FileItem(url: URL(fileURLWithPath: "/tmp/.hidden"), name: ".hidden", isDirectory: false)
        await reads.finish(hidden: true, items: [latest])
        while nav.isLoading { await Task.yield() }
        await reads.finish(hidden: false, items: [])
        await first.value
        #expect(nav.items == [latest])
        #expect(!nav.isLoading)
    }
    @Test(.timeLimit(.minutes(1))) func canceledReloadDoesNotPublishAndClearsLoading() async {
        let reads = DirectoryReads()
        let nav = NavigationState(initialURL: URL(fileURLWithPath: "/tmp"), readDirectory: { _, hidden in
            try await reads.read(hidden: hidden)
        })
        let task = Task { await nav.reloadCurrentDirectory() }
        while !(await reads.hasRead(hidden: false)) { await Task.yield() }
        task.cancel()
        await reads.finish(hidden: false, items: [FileItem(url: URL(fileURLWithPath: "/tmp/old"), name: "old", isDirectory: false)])
        await task.value
        #expect(nav.items.isEmpty)
        #expect(!nav.isLoading)
    }


    @Test func largeFolderReportsItsItemsInBatches() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for index in 0..<5000 { FileManager.default.createFile(atPath: folder.appendingPathComponent("\(index)").path, contents: nil) }
        let batches = Batches()
        let items = try await FileSystemService.shared.contentsOfDirectory(at: folder) { partial, total in
            await batches.add(partial.count, total)
        }
        #expect(items.count == 5000)
        // Doubling batches keep re-sorting linear in the folder size.
        #expect(await batches.seen == [[1000, 5000], [2000, 5000], [4000, 5000]])
    }
}

private actor Batches {
    var seen: [[Int]] = []
    func add(_ count: Int, _ total: Int) { seen.append([count, total]) }
}
