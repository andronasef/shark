import XCTest
@testable import Shark

@MainActor
final class SpringLoaderTests: XCTestCase {
    private let delayKey = "com.apple.springing.delay"
    private let enabledKey = "com.apple.springing.enabled"

    override func setUp() {
        UserDefaults.standard.set(0.05, forKey: delayKey)
        UserDefaults.standard.removeObject(forKey: enabledKey)
    }

    override func tearDown() {
        SpringLoader.shared.cancel()
        UserDefaults.standard.removeObject(forKey: delayKey)
        UserDefaults.standard.removeObject(forKey: enabledKey)
    }

    func testFiresAfterDelayWhileTargeted() async throws {
        var fired = 0
        SpringLoader.shared.target(true, id: "a") { fired += 1 }
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(fired, 1)
    }

    func testLeavingTargetCancels() async throws {
        var fired = 0
        SpringLoader.shared.target(true, id: "a") { fired += 1 }
        SpringLoader.shared.target(false, id: "a") { }
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(fired, 0)
    }

    func testMovingToAnotherTargetReplacesThePendingOne() async throws {
        var fired: [String] = []
        SpringLoader.shared.target(true, id: "a") { fired.append("a") }
        SpringLoader.shared.target(true, id: "b") { fired.append("b") }
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(fired, ["b"])
    }

    func testSystemPreferenceCanDisableIt() async throws {
        UserDefaults.standard.set(false, forKey: enabledKey)
        var fired = 0
        SpringLoader.shared.target(true, id: "a") { fired += 1 }
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(fired, 0)
    }
}
