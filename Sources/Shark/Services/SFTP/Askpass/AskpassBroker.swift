#if Sparkle
import Foundation
import Observation

/// What a sheet shows for one prompt.
struct AskpassSheetModel: Identifiable, Equatable {
    let id = UUID()
    let attempt: String
    let kind: AskpassKind
    let target: AskpassTarget
    /// ssh's own text. Untrusted: only ever shown verbatim.
    let prompt: String
    /// The secret typed just before was refused.
    var wrongSecret = false
    /// The Keychain secret that was supplied silently was refused.
    var savedSecretRejected = false
    var rememberDefault = false
}

struct AskpassSheetAnswer: Equatable {
    /// nil cancels. For a host key the text is "yes".
    var text: String?
    var remember = false

    static let cancel = AskpassSheetAnswer(text: nil)
    static let trust = AskpassSheetAnswer(text: "yes")
}

/// Decides how each ssh prompt is answered: silently from the Keychain, through a sheet, or by cancelling.
/// Everything here runs on the main actor; the sheet is whatever `current` says.
@MainActor @Observable
final class AskpassBroker: AskpassHandling {
    static let shared = AskpassBroker()
    /// ssh itself allows 3 tries; this is the ceiling on prompts of every kind in one attempt.
    static let maxPromptsPerAttempt = 5

    typealias Presenter = (AskpassSheetModel) async -> AskpassSheetAnswer

    /// The sheet on screen. Prompts for the same server wait their turn.
    private(set) var current: AskpassSheetModel?

    @ObservationIgnored private let store: any SecretStoring
    @ObservationIgnored private var presenter: Presenter?
    @ObservationIgnored private var attempts: [String: Attempt] = [:]
    @ObservationIgnored private var currentContinuation: CheckedContinuation<AskpassSheetAnswer, Never>?
    @ObservationIgnored private var waiters: [CheckedContinuation<Void, Never>] = []

    private struct Attempt {
        enum Source { case keychain, typed }
        var prompts = 0
        /// The user cancelled a prompt. ssh retries a refused password up to 3 times, so later prompts of
        /// this attempt are cancelled without a sheet.
        var cancelled = false
        var answered: [String: Source] = [:]
        /// Secrets to store once the connection succeeds, by account.
        var pending: [String: String] = [:]
        var remember: [String: Bool] = [:]
    }

    /// `presenter` replaces the sheet; tests use it to script answers.
    init(store: any SecretStoring = KeychainStore.shared, presenter: Presenter? = nil) {
        self.store = store
        self.presenter = presenter
    }

    // MARK: AskpassHandling

    func answer(_ request: AskpassRequest) async -> AskpassReply {
        var attempt = attempts[request.attempt] ?? Attempt()
        attempt.prompts += 1
        guard attempt.prompts <= Self.maxPromptsPerAttempt, !attempt.cancelled else {
            attempts[request.attempt] = attempt
            return .cancelled
        }
        attempts[request.attempt] = attempt

        let kind = AskpassClassifier.classify(request.prompt)
        let target = AskpassTarget(label: request.server)
        var model = AskpassSheetModel(attempt: request.attempt, kind: kind, target: target, prompt: request.prompt)

        var account: String?
        switch kind {
        case .password: account = AskpassAccount.password(server: request.server)
        case .passphrase(let path?): account = AskpassAccount.passphrase(keyPath: path, server: request.server)
        default: break
        }
        if let account {
            switch attempts[request.attempt]?.answered[account] {
            case nil:
                if let saved = store.secret(account: account) {
                    attempts[request.attempt]?.answered[account] = .keychain
                    return AskpassReply(reply: saved, cancel: false)
                }
            case .keychain?:
                model.savedSecretRejected = true
                model.rememberDefault = true
            case .typed?:
                model.wrongSecret = true
                model.rememberDefault = attempts[request.attempt]?.remember[account] ?? false
            }
        }

        let result = await present(model)
        // The attempt may have ended while the sheet was open.
        guard attempts[request.attempt] != nil else { return .cancelled }
        guard let text = result.text else {
            attempts[request.attempt]?.cancelled = true
            return .cancelled
        }
        if let account {
            attempts[request.attempt]?.answered[account] = .typed
            attempts[request.attempt]?.remember[account] = result.remember
            attempts[request.attempt]?.pending[account] = result.remember ? text : nil
        }
        return AskpassReply(reply: text, cancel: false)
    }

    func finish(attempt id: String, server: SFTPServer, succeeded: Bool) async {
        let attempt = attempts.removeValue(forKey: id)
        if succeeded {
            // A code is never in `pending`, so nothing but passwords and passphrases can reach the Keychain.
            for (account, secret) in attempt?.pending ?? [:] { try? store.save(secret, account: account) }
        }
        if current?.attempt == id { resolveCurrent(.cancel) }
    }

    // MARK: Sheet

    private func present(_ model: AskpassSheetModel) async -> AskpassSheetAnswer {
        if let presenter { return await presenter(model) }
        while current != nil { await withCheckedContinuation { waiters.append($0) } }
        guard attempts[model.attempt] != nil else {
            // This waiter was handed the turn but its attempt is over: pass the turn on, or the rest wait forever.
            if current == nil, !waiters.isEmpty { waiters.removeFirst().resume() }
            return .cancel
        }
        current = model
        return await withCheckedContinuation { currentContinuation = $0 }
    }

    /// The sheet's buttons call this; so does closing the sheet any other way.
    func resolveCurrent(_ answer: AskpassSheetAnswer) {
        guard current != nil else { return }
        current = nil
        let continuation = currentContinuation
        currentContinuation = nil
        continuation?.resume(returning: answer)
        if !waiters.isEmpty { waiters.removeFirst().resume() }
    }
}
#endif
