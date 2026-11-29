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
}
