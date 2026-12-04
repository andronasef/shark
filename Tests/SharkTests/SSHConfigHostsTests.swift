#if Sparkle
import XCTest
@testable import Shark

final class SSHConfigHostsTests: XCTestCase {
    func testExtractsPlainHostsAlphabetically() {
        let text = "Host web1 web2\nHost *.corp\nHost !bad\nhost=db\n# Host commented\nMatch host x\n  Host  indented"
        XCTAssertEqual(SSHConfigHosts.hosts(in: text), ["db", "indented", "web1", "web2"])
    }

    func testIgnoresOptionsPatternsAndDuplicates() {
        let text = "Host a\n  HostName a.example.com\nHost a b? c*\nHost = d # note\nHost a"
        XCTAssertEqual(SSHConfigHosts.hosts(in: text), ["a", "d"])
    }

    func testMissingFileGivesNoHosts() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("no-such-ssh-config-\(UUID().uuidString)")
        XCTAssertEqual(SSHConfigHosts.load(from: url), [])
    }

    func testLoadReadsAFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ssh-config-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: url) }
        try "Host box\n  User me\n".write(to: url, atomically: true, encoding: .utf8)
        XCTAssertEqual(SSHConfigHosts.load(from: url), ["box"])
    }

    func testTwoHundredHostsAllParse() {
        let text = (0..<200).map { "Host server\(String(format: "%03d", $0))\n  HostName 10.0.0.\($0 % 250)\n" }.joined()
        let hosts = SSHConfigHosts.hosts(in: text)
        XCTAssertEqual(hosts.count, 200)
        XCTAssertEqual(hosts.first, "server000")
    }

    /// UI-SPEC backstop: 200 hosts plus wildcard patterns yield exactly the 200 names.
    func testTwoHundredHosts() {
        let names = (1...200).map { String(format: "srv-%03d", $0) }
        let text = names.map { "Host \($0)\n  HostName \($0).example.com\n" }.joined() + "Host *\n  ServerAliveInterval 30\nHost *.internal\n  User ops\n"
        let hosts = SSHConfigHosts.hosts(in: text)
        XCTAssertEqual(hosts, names)
        XCTAssertFalse(hosts.contains { $0.contains("*") })
    }
}
#endif
