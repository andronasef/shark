import Foundation
import Testing
@testable import Shark

private actor SizeReads {
    private var pending: [URL: CheckedContinuation<Int64?, Never>] = [:]
    func read(_ url: URL) async -> Int64? {
        await withCheckedContinuation { pending[url] = $0 }
    }
    func started(_ url: URL) -> Bool { pending[url] != nil }
    func finish(_ url: URL, size: Int64) { pending.removeValue(forKey: url)?.resume(returning: size) }
}

private actor Counter {
    private(set) var value = 0
    func add() { value += 1 }
}

@MainActor
struct FolderSizeTests {
    @Test func selectionTotalUpdatesAfterCalculationAndRecalculation() async {
        let folder = URL(fileURLWithPath: "/tmp/selected-folder")
        let file = URL(fileURLWithPath: "/tmp/selected-file")
        let reads = SizeReads()
        let calculator = FolderSizeCalculator(concurrency: 1) { url, _ in await reads.read(url) }
        let state = NavigationState(initialURL: folder.deletingLastPathComponent())
        state.items = [FileItem(url: folder, name: "folder", isDirectory: true),
                       FileItem(url: file, name: "file", isDirectory: false, fileSize: 12)]
        state.selectedItemIDs = [folder, file]
        #expect(state.selectedTotalSize(using: calculator) == nil)
        #expect(!state.isCalculatingSelection(using: calculator))
        for size: Int64 in [100, 250] {
            calculator.requestSize(for: folder)
            #expect(state.isCalculatingSelection(using: calculator))
            while !(await reads.started(folder)) { await Task.yield() }
            await reads.finish(folder, size: size)
            while calculator.isCalculating(url: folder) { await Task.yield() }
            #expect(state.selectedTotalSize(using: calculator) == size + 12)
        }
        state.selectedItemIDs = [file]
        #expect(state.selectedTotalSize(using: calculator) == 12)
        state.selectedItemIDs = [folder]
        calculator.clearCache()
        #expect(state.selectedTotalSize(using: calculator) == nil)
    }

    @Test func packageContentsCountTowardSizeAndItems() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let fm = FileManager.default
        try fm.createDirectory(at: root.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("Foo.app/Contents/MacOS"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try Data(count: 3).write(to: root.appendingPathComponent("file"))
        try Data(count: 5).write(to: root.appendingPathComponent("sub/file"))
        try Data(count: 7).write(to: root.appendingPathComponent("Foo.app/Contents/MacOS/bin"))
        let calculator = FolderSizeCalculator()
        calculator.requestSize(for: root)
        let deadline = ContinuousClock.now + .seconds(5)
        while calculator.isCalculating(url: root), ContinuousClock.now < deadline { await Task.yield() }
        #expect(calculator.size(for: root) == 15)
        #expect(calculator.progress(for: root) == FolderSize(bytes: 15, items: 7))
    }

    @Test(.timeLimit(.minutes(1))) func liveProgressIsVisibleWhileCalculating() async {
        let reads = SizeReads()
        let url = URL(fileURLWithPath: "/tmp/size-live")
        let calculator = FolderSizeCalculator(concurrency: 1) { url, progress in
            progress.record(bytes: 10)
            progress.record(bytes: 5)
            return await reads.read(url)
        }
        calculator.requestSize(for: url)
        while !(await reads.started(url)) { await Task.yield() }
        #expect(calculator.isCalculating(url: url))
        #expect(calculator.progress(for: url) == FolderSize(bytes: 15, items: 2))
        await reads.finish(url, size: 15)
        while calculator.isCalculating(url: url) { await Task.yield() }
        #expect(calculator.progress(for: url) == FolderSize(bytes: 15, items: 2))
        #expect(calculator.size(for: url) == 15)
    }

    @Test(.timeLimit(.minutes(1))) func cancelCachesNothingAndKeepsFinishedResults() async {
        let reads = SizeReads()
        let a = URL(fileURLWithPath: "/tmp/size-ca")
        let b = URL(fileURLWithPath: "/tmp/size-cb")
        let c = URL(fileURLWithPath: "/tmp/size-cc")
        let calculator = FolderSizeCalculator(concurrency: 1) { url, _ in await reads.read(url) }
        calculator.requestSize(for: a)
        calculator.requestSize(for: b)
        while !(await reads.started(a)) { await Task.yield() }
        calculator.cancel(b)
        calculator.cancel(a)
        #expect(!calculator.isCalculating(url: a) && !calculator.isCalculating(url: b))
        #expect(calculator.progress(for: a) == nil)
        calculator.requestSize(for: c)
        await reads.finish(a, size: 100)
        while !(await reads.started(c)) { await Task.yield() }
        #expect(await !reads.started(b))
        #expect(calculator.size(for: a) == nil)
        await reads.finish(c, size: 7)
        while calculator.isCalculating(url: c) { await Task.yield() }
        calculator.cancel(c)
        #expect(calculator.size(for: c) == 7)
    }

    @Test(.timeLimit(.minutes(1))) func aSecondRequesterKeepsTheScanAndARequeueScansOnce() async {
        let reads = SizeReads()
        let busy = URL(fileURLWithPath: "/tmp/size-busy"), shared = URL(fileURLWithPath: "/tmp/size-shared")
        let starts = Counter()
        let calculator = FolderSizeCalculator(concurrency: 1) { url, _ in
            if url == shared { await starts.add() }
            return await reads.read(url)
        }
        calculator.requestSize(for: busy)
        while !(await reads.started(busy)) { await Task.yield() }
        // Queued behind `busy`: cancelled and asked for again, it must still be scanned only once.
        calculator.requestSize(for: shared)
        calculator.cancel(shared)
        calculator.requestSize(for: shared)
        calculator.requestSize(for: shared)  // a second requester, e.g. a size window over Disk Usage
        calculator.cancel(shared)            // the window closes
        #expect(calculator.isCalculating(url: shared))
        await reads.finish(busy, size: 1)
        while !(await reads.started(shared)) { await Task.yield() }
        await reads.finish(shared, size: 40)
        while calculator.isCalculating(url: shared) { await Task.yield() }
        #expect(calculator.size(for: shared) == 40)
        #expect(await starts.value == 1)
    }

    @Test func independentCalculatorReceivesItsOwnResult() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data([1, 2, 3]).write(to: root.appendingPathComponent("file"))
        let calculator = FolderSizeCalculator()
        calculator.requestSize(for: root)
        let deadline = ContinuousClock.now + .seconds(2)
        while calculator.isCalculating(url: root), ContinuousClock.now < deadline {
            await Task.yield()
        }
        #expect(!calculator.isCalculating(url: root))
        #expect(calculator.size(for: root) == 3)
    }

    @Test(.timeLimit(.minutes(1))) func resetRejectsOldResultsAndKeepsOccupiedSlotsBounded() async {
        let reads = SizeReads()
        let a = URL(fileURLWithPath: "/tmp/size-a")
        let b = URL(fileURLWithPath: "/tmp/size-b")
        let calculator = FolderSizeCalculator(concurrency: 1) { url, _ in await reads.read(url) }
        calculator.requestSize(for: a)
        while !(await reads.started(a)) { await Task.yield() }
        calculator.clearCache()
        calculator.requestSize(for: b)
        #expect(await !reads.started(b))
        await reads.finish(a, size: 100)
        while !(await reads.started(b)) { await Task.yield() }
        #expect(calculator.size(for: a) == nil)
        await reads.finish(b, size: 7)
        while calculator.isCalculating(url: b) { await Task.yield() }
        #expect(calculator.size(for: b) == 7)
    }
}
