import XCTest
@testable import Shark

final class AncestorChainTests: XCTestCase {
    func testRootTerminatesForEveryURLForm() {
        for url in [URL(fileURLWithPath: "/"), URL(fileURLWithPath: "/", isDirectory: true), URL(string: "file:///")!] {
            XCTAssertEqual(url.ancestorChain.map(\.path), ["/"], "\(url)")
        }
    }

    func testChainRunsRootFirstAndEndsAtTheURLItself() {
        let url = URL(fileURLWithPath: "/Users/andrew/Documents", isDirectory: true)
        XCTAssertEqual(url.ancestorChain.map(\.path), ["/", "/Users", "/Users/andrew", "/Users/andrew/Documents"])
        XCTAssertEqual(url.ancestorChain.last, url.standardizedFileURL)
    }

    func testDotDotAndTrailingSlashAreNormalised() {
        let url = URL(fileURLWithPath: "/Users/andrew/../andrew/Documents/")
        XCTAssertEqual(url.ancestorChain.map(\.path), ["/", "/Users", "/Users/andrew", "/Users/andrew/Documents"])
    }

    #if Sparkle
    private func remote(_ path: String, port: Int? = nil) -> SFTPLocation {
        SFTPLocation(server: SFTPServer(user: "alice", host: "example.com", port: port), path: path)
    }

    func testRemoteChainIsSFTPURLsOnTheSameServer() throws {
        let leaf = remote("/var/www").url
        let chain = leaf.ancestorChain
        XCTAssertEqual(chain.compactMap { SFTPLocation(url: $0)?.path }, ["/", "/var", "/var/www"])
        XCTAssertTrue(chain.allSatisfy { $0.scheme == "sftp" && $0.host == "example.com" && $0.user == "alice" })
        XCTAssertTrue(chain.allSatisfy { $0.path == "/" || !$0.absoluteString.hasSuffix("/") })
        XCTAssertEqual(chain.last, leaf)
    }

    func testRemoteRootChainIsOneElement() {
        let root = remote("/").url
        XCTAssertEqual(root.ancestorChain, [root])
    }

    func testRemotePathWithSpacesStaysCanonical() throws {
        let leaf = remote("/my files/a b").url
        XCTAssertEqual(leaf.ancestorChain.compactMap { SFTPLocation(url: $0)?.path }, ["/", "/my files", "/my files/a b"])
        XCTAssertEqual(leaf.ancestorChain.last, leaf)
    }

    func testDisplayPathShowsThePortOnlyWhenItIsNot22() {
        XCTAssertEqual(remote("/var/www", port: 2222).displayPath, "alice@example.com:2222:/var/www")
        XCTAssertEqual(remote("/var/www", port: 22).displayPath, "alice@example.com:/var/www")
        XCTAssertEqual(remote("/var/www").displayPath, "alice@example.com:/var/www")
        XCTAssertEqual(remote("").displayPath, "alice@example.com:~")
        XCTAssertEqual(remote("/var/www", port: 2222).url.pathBarTooltip, "alice@example.com:2222:/var/www")
        XCTAssertEqual(remote("/var/www").url.copyablePath, "/var/www")
    }

    func testTitleIsFolderThenHost() {
        XCTAssertEqual(remote("/var/www").title, "www — example.com")
        XCTAssertEqual(remote("/").title, "example.com")
        XCTAssertEqual(remote("").title, "example.com")
    }

    func testParentStopsAtTheRoot() {
        XCTAssertEqual(remote("/var/www").parent?.path, "/var")
        XCTAssertEqual(remote("/var").parent?.path, "/")
        XCTAssertNil(remote("/").parent)
    }
    #endif
}
