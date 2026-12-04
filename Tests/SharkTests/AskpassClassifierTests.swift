#if Sparkle
import XCTest
@testable import Shark

final class AskpassClassifierTests: XCTestCase {
    func testOlderHostKeyPromptGivesTypeAndFingerprint() {
        let prompt = "The authenticity of host '[127.0.0.1]:2222 ([127.0.0.1]:2222)' can't be established.\nED25519 key fingerprint is SHA256:abc+/=.\nAre you sure you want to continue connecting (yes/no/[fingerprint])? "
        XCTAssertEqual(AskpassClassifier.classify(prompt), .hostKey(keyType: "ED25519", fingerprint: "SHA256:abc+/="))
    }

    /// The text OpenSSH 10.3 sent through the helper (colon after "is", an extra line, no full stop).
    func testRealHostKeyPromptFromOpenSSH10() {
        let prompt = "The authenticity of host '[127.0.0.1]:64231 ([127.0.0.1]:64231)' can't be established.\nED25519 key fingerprint is: SHA256:pa0aAK65AUE84O1DRbAYSEeTBPhD/SBDzcGmPVHd5Mo\nThis key is not known by any other names.\nAre you sure you want to continue connecting (yes/no/[fingerprint])? "
        XCTAssertEqual(AskpassClassifier.classify(prompt),
                       .hostKey(keyType: "ED25519", fingerprint: "SHA256:pa0aAK65AUE84O1DRbAYSEeTBPhD/SBDzcGmPVHd5Mo"))
    }

    func testHostKeyWithoutParsableFingerprint() {
        XCTAssertEqual(AskpassClassifier.classify("Are you sure you want to continue connecting (yes/no)? "),
                       .hostKey(keyType: nil, fingerprint: nil))
        XCTAssertEqual(AskpassClassifier.classify("Please type 'yes', 'no' or the fingerprint: "),
                       .hostKey(keyType: nil, fingerprint: nil))
    }

    func testPassphrase() {
        XCTAssertEqual(AskpassClassifier.classify("Enter passphrase for key '/Users/a/.ssh/id_ed25519': "),
                       .passphrase(keyPath: "/Users/a/.ssh/id_ed25519"))
    }

    func testPassword() {
        XCTAssertEqual(AskpassClassifier.classify("alice@example.com's password: "), .password)
        XCTAssertEqual(AskpassClassifier.classify("Password:"), .password)
    }

    func testEverythingElseIsACode() {
        XCTAssertEqual(AskpassClassifier.classify("Verification code: "), .otp(prompt: "Verification code:"))
        XCTAssertEqual(AskpassClassifier.classify(""), .otp(prompt: ""))
        let long = String(repeating: "x", count: 300)
        guard case .otp(let capped) = AskpassClassifier.classify(long) else { return XCTFail("not a code") }
        XCTAssertEqual(capped.count, AskpassClassifier.maxPromptLength)
    }

    func testTargetParsesTheServerLabel() {
        XCTAssertEqual(AskpassTarget(label: "alice@example.com:2222"),
                       AskpassTarget(label: "alice@example.com:2222"))
        let target = AskpassTarget(label: "alice@example.com:2222")
        XCTAssertEqual(target.destination, "alice@example.com")
        XCTAssertEqual(target.host, "example.com")
        XCTAssertEqual(target.port, 2222)
        XCTAssertEqual(AskpassTarget(label: "myalias:22").host, "myalias")
    }
}
#endif
