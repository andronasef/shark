import XCTest
@testable import Shark

final class CloudStateTests: XCTestCase {
    private func state(ubiq: Bool = true, status: URLUbiquitousItemDownloadingStatus? = .current,
                       down: Bool = false, up: Bool = false, error: String? = nil) -> CloudState {
        CloudState.make(isUbiquitous: ubiq, status: status, isDownloading: down, isUploading: up, errorMessage: error)
    }

    func testPlainFilesAndSyncedFilesShowNoBadge() {
        XCTAssertEqual(state(ubiq: false), .notCloud)
        XCTAssertEqual(state(), .synced)
        XCTAssertFalse(state().needsBadge)
        XCTAssertFalse(CloudState.notCloud.needsBadge)
    }

    func testCloudOnlyDownloadingUploadingAndErrorAreDistinct() {
        XCTAssertEqual(state(status: .notDownloaded), .cloudOnly)
        XCTAssertEqual(state(status: .notDownloaded, down: true), .downloading)
        XCTAssertEqual(state(up: true), .uploading)
        XCTAssertEqual(state(status: .notDownloaded, error: "offline"), .error("offline"))
        for s in [CloudState.cloudOnly, .downloading, .uploading, .error("x")] { XCTAssertTrue(s.needsBadge) }
    }

    func testRealLocalFileIsNotACloudItem() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-\(UUID().uuidString).txt")
        try "x".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(CloudState.read(url).state, .notCloud)
        XCTAssertFalse(CloudState.read(url).isShared)
    }

    func testWaitReturnsImmediatelyForALocalFile() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-\(UUID().uuidString).txt")
        try "x".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        try await CloudService.waitUntilDownloaded(url)
    }

    func testWaitGivesUpWhenTheDownloadNeverFinishes() async {
        do {
            try await CloudService.waitUntilDownloaded(URL(fileURLWithPath: "/tmp/x"), interval: .milliseconds(5),
                                                       timeout: .milliseconds(30), state: { _ in .cloudOnly })
            XCTFail("expected a timeout")
        } catch {
            XCTAssertTrue(error is CloudError)
        }
    }

    /// A cell hides its children from VoiceOver, so the tags and iCloud state must be in its value.
    func testCellAccessibilityValueSpeaksTagsAndCloudState() {
        func item(tags: [FileTag] = [], cloud: CloudState = .notCloud) -> FileItem {
            FileItem(url: URL(fileURLWithPath: "/a/b.txt"), name: "b.txt", isDirectory: false, kindDescription: "Text", cloudState: cloud, tags: tags)
        }
        XCTAssertEqual(item().accessibilityValue, "Text")
        XCTAssertEqual(item(tags: [FileTag(name: "Red", color: 6)]).accessibilityValue, "Text, \(TagDots.label([FileTag(name: "Red", color: 6)]))")
        XCTAssertTrue(item(cloud: .cloudOnly).accessibilityValue.hasSuffix(CloudBadge.description(for: item(cloud: .cloudOnly))!))
    }
}
