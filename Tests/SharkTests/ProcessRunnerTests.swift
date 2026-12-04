import XCTest
@testable import Shark

final class ProcessRunnerTests: XCTestCase {
    func testReturnsTheExitStatus() async throws {
        let ok = try await ProcessRunner.run("/usr/bin/true", [])
        let bad = try await ProcessRunner.run("/usr/bin/false", [])
        XCTAssertEqual(ok, 0)
        XCTAssertEqual(bad, 1)
    }

    func testCancellingTheTaskTerminatesTheProcess() async {
        let started = Date()
        let task = Task { try await ProcessRunner.run("/bin/sleep", ["30"]) }
        try? await Task.sleep(nanoseconds: 200_000_000)
        task.cancel()
        let result = await task.result
        XCTAssertThrowsError(try result.get())
        XCTAssertLessThan(Date().timeIntervalSince(started), 10, "sleep 30 was killed, not waited out")
    }

    /// Runs a tool with its stdout in a temp file and returns what it printed.
    private func output(of executable: String, _ arguments: [String] = [],
                        environment: [String: String]? = nil, standardInput: Data? = nil) async throws -> String {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("runner-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: file) }
        let handle = try FileHandle(forWritingTo: file)
        let status = try await ProcessRunner.run(executable, arguments, standardOutput: handle,
                                                 environment: environment, standardInput: standardInput)
        try handle.close()
        XCTAssertEqual(status, 0)
        return try String(contentsOf: file, encoding: .utf8)
    }

    func testEnvironmentIsMergedOverTheInheritedOne() async throws {
        let text = try await output(of: "/usr/bin/env", environment: ["SHARK_PROBE": "1"])
        XCTAssertTrue(text.contains("SHARK_PROBE=1"))
        XCTAssertTrue(text.contains("HOME="), "the inherited environment stays")
    }

    func testStandardInputIsWrittenAndClosed() async throws {
        let text = try await output(of: "/bin/cat", standardInput: Data("hello\n".utf8))
        XCTAssertEqual(text, "hello\n")
    }

    func testAToolThatIgnoresItsInputDoesNotKillTheApp() async throws {
        let big = Data(count: 4 * 1024 * 1024)
        let status = try await ProcessRunner.run("/usr/bin/true", [], standardInput: big)
        XCTAssertEqual(status, 0)
    }
}
