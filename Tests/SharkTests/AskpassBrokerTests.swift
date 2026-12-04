#if Sparkle
import XCTest
import os
@testable import Shark

private final class MemoryStore: SecretStoring, @unchecked Sendable {
    private let items = OSAllocatedUnfairLock(initialState: [String: String]())
    var all: [String: String] { items.withLock { $0 } }
    func secret(account: String) -> String? { items.withLock { $0[account] } }
    func save(_ secret: String, account: String) throws { items.withLock { $0[account] = secret } }
    func delete(account: String) { items.withLock { $0[account] = nil } }
}

@MainActor
final class AskpassBrokerTests: XCTestCase {
    private let server = "alice@example.com:22"
    private let passwordPrompt = "alice@example.com's password: "

    private func request(_ prompt: String, attempt: String = "a1") -> AskpassRequest {
        AskpassRequest(token: "t", server: server, attempt: attempt, prompt: prompt)
    }

    /// Scripted sheets: each model shown is recorded and answered from `answers` in order.
    private func broker(store: MemoryStore, answers: [AskpassSheetAnswer], shown: ShownSheets) -> AskpassBroker {
        let queue = OSAllocatedUnfairLock(initialState: answers)
        return AskpassBroker(store: store) { model in
            shown.models.append(model)
            return queue.withLock { $0.isEmpty ? .cancel : $0.removeFirst() }
        }
    }

    final class ShownSheets { var models: [AskpassSheetModel] = [] }

    func testSixthPromptIsCancelledWithoutASheet() async {
        let shown = ShownSheets()
        let broker = broker(store: MemoryStore(), answers: Array(repeating: AskpassSheetAnswer(text: "x"), count: 10), shown: shown)
        for _ in 0..<5 { _ = await broker.answer(request("Verification code: ")) }
        XCTAssertEqual(shown.models.count, 5)
        let sixth = await broker.answer(request("Verification code: "))
        XCTAssertTrue(sixth.cancel)
        XCTAssertEqual(shown.models.count, 5)
    }

    func testSavedPasswordIsSilentThenRejectedShowsTheSheet() async {
        let store = MemoryStore()
        try? store.save("old", account: AskpassAccount.password(server: server))
        let shown = ShownSheets()
        let broker = broker(store: store, answers: [AskpassSheetAnswer(text: "new", remember: true)], shown: shown)

        let first = await broker.answer(request(passwordPrompt))
        XCTAssertEqual(first.reply, "old")
        XCTAssertTrue(shown.models.isEmpty)

        let second = await broker.answer(request(passwordPrompt))
        XCTAssertEqual(second.reply, "new")
        XCTAssertEqual(shown.models.count, 1)
        XCTAssertTrue(shown.models[0].savedSecretRejected)
        XCTAssertTrue(shown.models[0].rememberDefault)

        await broker.finish(attempt: "a1", server: SFTPServer(user: "alice", host: "example.com", port: nil), succeeded: true)
        XCTAssertEqual(store.secret(account: AskpassAccount.password(server: server)), "new", "a correct entry replaces the old one")
    }

    func testRememberedAnswerIsWrittenOnlyAfterSuccess() async {
        let account = AskpassAccount.password(server: server)
        let target = SFTPServer(user: "alice", host: "example.com", port: nil)

        let okStore = MemoryStore()
        let ok = broker(store: okStore, answers: [AskpassSheetAnswer(text: "pw", remember: true)], shown: ShownSheets())
        _ = await ok.answer(request(passwordPrompt))
        XCTAssertNil(okStore.secret(account: account), "nothing is stored before the connection works")
        await ok.finish(attempt: "a1", server: target, succeeded: true)
        XCTAssertEqual(okStore.secret(account: account), "pw")

        let failStore = MemoryStore()
        let failed = broker(store: failStore, answers: [AskpassSheetAnswer(text: "pw", remember: true)], shown: ShownSheets())
        _ = await failed.answer(request(passwordPrompt))
        await failed.finish(attempt: "a1", server: target, succeeded: false)
        XCTAssertTrue(failStore.all.isEmpty)

        let forgetStore = MemoryStore()
        let notRemembered = broker(store: forgetStore, answers: [AskpassSheetAnswer(text: "pw", remember: false)], shown: ShownSheets())
        _ = await notRemembered.answer(request(passwordPrompt))
        await notRemembered.finish(attempt: "a1", server: target, succeeded: true)
        XCTAssertTrue(forgetStore.all.isEmpty)
    }

    func testCodeIsNeverStored() async {
        let store = MemoryStore()
        let broker = broker(store: store, answers: [AskpassSheetAnswer(text: "123456", remember: true)], shown: ShownSheets())
        let reply = await broker.answer(request("Verification code: "))
        XCTAssertEqual(reply.reply, "123456")
        await broker.finish(attempt: "a1", server: SFTPServer(user: "alice", host: "example.com", port: nil), succeeded: true)
        XCTAssertTrue(store.all.isEmpty)
    }

    func testAnotherPasswordPromptAfterAnAnswerShowsWrongSecret() async {
        let shown = ShownSheets()
        let broker = broker(store: MemoryStore(), answers: [AskpassSheetAnswer(text: "bad"), AskpassSheetAnswer(text: "good")], shown: shown)
        _ = await broker.answer(request(passwordPrompt))
        _ = await broker.answer(request(passwordPrompt))
        XCTAssertFalse(shown.models[0].wrongSecret)
        XCTAssertTrue(shown.models[1].wrongSecret)
    }

    func testCancelAnswersWithCancelAndHostKeyTrustSendsYes() async {
        let shown = ShownSheets()
        let broker = broker(store: MemoryStore(), answers: [.cancel, .trust], shown: shown)
        let cancelled = await broker.answer(request(passwordPrompt))
        XCTAssertTrue(cancelled.cancel)
        let prompt = "ED25519 key fingerprint is: SHA256:abc\nAre you sure you want to continue connecting (yes/no/[fingerprint])? "
        let trusted = await broker.answer(request(prompt, attempt: "a2"))
        XCTAssertEqual(trusted.reply, "yes")
        XCTAssertEqual(shown.models.last?.kind, .hostKey(keyType: "ED25519", fingerprint: "SHA256:abc"))
    }

    func testAfterACancelLaterPromptsOfTheAttemptShowNoSheet() async {
        let shown = ShownSheets()
        let broker = broker(store: MemoryStore(), answers: [.cancel, AskpassSheetAnswer(text: "late")], shown: shown)
        let first = await broker.answer(request(passwordPrompt))
        XCTAssertTrue(first.cancel)
        // ssh asks again after a refused password; the user already cancelled.
        let second = await broker.answer(request(passwordPrompt))
        XCTAssertTrue(second.cancel)
        XCTAssertEqual(shown.models.count, 1)
        // A new attempt starts clean.
        let other = await broker.answer(request(passwordPrompt, attempt: "a2"))
        XCTAssertEqual(other.reply, "late")
    }

    func testPassphraseIsBoundToItsServer() async {
        let store = MemoryStore()
        try? store.save("pp", account: AskpassAccount.passphrase(keyPath: "/k", server: "alice@other.com:22"))
        let shown = ShownSheets()
        let broker = broker(store: store, answers: [AskpassSheetAnswer(text: "typed")], shown: shown)
        let reply = await broker.answer(request("Enter passphrase for key '/k': "))
        XCTAssertEqual(reply.reply, "typed", "another server's saved passphrase is not offered")
        XCTAssertEqual(shown.models.count, 1)
    }

    func testFinishClosesASheetStillOpenForThatAttempt() async {
        let broker = AskpassBroker(store: MemoryStore())
        let pending = Task { await broker.answer(request(passwordPrompt)) }
        for _ in 0..<50 where broker.current == nil { try? await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertNotNil(broker.current)
        await broker.finish(attempt: "a1", server: SFTPServer(user: "alice", host: "example.com", port: nil), succeeded: false)
        let reply = await pending.value
        XCTAssertTrue(reply.cancel)
        XCTAssertNil(broker.current)
    }

    /// A waiting prompt whose attempt ended hands its turn on, so the prompt behind it still gets a sheet.
    func testEndedWaiterPassesTheTurnOn() async {
        let broker = AskpassBroker(store: MemoryStore())
        let server = SFTPServer(user: "alice", host: "example.com", port: nil)
        func waitFor(_ attempt: String) async {
            for _ in 0..<100 where broker.current?.attempt != attempt { try? await Task.sleep(nanoseconds: 10_000_000) }
        }
        let first = Task { await broker.answer(request(passwordPrompt, attempt: "a1")) }
        await waitFor("a1")
        let second = Task { await broker.answer(request(passwordPrompt, attempt: "a2")) }
        try? await Task.sleep(nanoseconds: 50_000_000)
        let third = Task { await broker.answer(request(passwordPrompt, attempt: "a3")) }
        try? await Task.sleep(nanoseconds: 50_000_000)

        await broker.finish(attempt: "a2", server: server, succeeded: false)
        broker.resolveCurrent(.cancel)
        _ = await first.value
        let secondReply = await second.value
        XCTAssertTrue(secondReply.cancel)
        await waitFor("a3")
        guard broker.current?.attempt == "a3" else { return XCTFail("the third prompt was stranded") }
        broker.resolveCurrent(AskpassSheetAnswer(text: "pw"))
        let thirdReply = await third.value
        XCTAssertEqual(thirdReply.reply, "pw")
    }

    /// Forgetting `host:22` must not take the passphrases saved for `alice@host:22`.
    func testPassphraseAccountsMatchTheirWholeServer() {
        XCTAssertEqual(AskpassAccount.passphraseServer(AskpassAccount.passphrase(keyPath: "/k", server: "alice@host:22")), "alice@host:22")
        XCTAssertEqual(AskpassAccount.passphraseServer(AskpassAccount.passphrase(keyPath: "/k", server: "host:22")), "host:22")
        XCTAssertEqual(AskpassAccount.passphraseServer(AskpassAccount.passphrase(keyPath: "/Users/a@b/.ssh/id", server: "host:22")), "host:22")
        XCTAssertEqual(AskpassAccount.passphraseServer(AskpassAccount.passphrase(keyPath: "/Users/a@b/.ssh/id", server: "bob@host:22")), "bob@host:22")
        XCTAssertNil(AskpassAccount.passphraseServer(AskpassAccount.password(server: "host:22")))
    }

    func testKeychainRoundTripUsesATestServiceName() throws {
        let store = KeychainStore(service: "Shark SFTP unit test \(UUID().uuidString)")
        let account = AskpassAccount.password(server: "alice@example.com:22")
        defer { store.delete(account: account) }
        try store.save("one", account: account)
        XCTAssertEqual(store.secret(account: account), "one")
        try store.save("two", account: account)
        XCTAssertEqual(store.secret(account: account), "two")
        store.deleteAll(for: SFTPServer(user: "alice", host: "example.com", port: nil))
        XCTAssertNil(store.secret(account: account))
    }
}
#endif
