#if Sparkle
import Foundation

/// What an ssh prompt is asking for. Prompts are classified by their text and never answered with a guess.
enum AskpassKind: Equatable {
    case hostKey(keyType: String?, fingerprint: String?)
    case passphrase(keyPath: String?)
    case password
    case otp(prompt: String)
}

enum AskpassClassifier {
    /// Longest server prompt shown as a field label (UI-SPEC section 2).
    static let maxPromptLength = 120

    static func classify(_ prompt: String) -> AskpassKind {
        if prompt.contains("(yes/no") || prompt.contains("type 'yes'") {
            let found = fingerprint(in: prompt)
            return .hostKey(keyType: found?.keyType, fingerprint: found?.fingerprint)
        }
        if prompt.hasPrefix("Enter passphrase for") {
            return .passphrase(keyPath: keyPath(in: prompt))
        }
        if prompt.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasSuffix("password:") {
            return .password
        }
        return .otp(prompt: String(prompt.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxPromptLength)))
    }

    /// ssh 10 prints "ED25519 key fingerprint is: SHA256:..."; older versions leave out the colon and add a full stop.
    private static func fingerprint(in prompt: String) -> (keyType: String, fingerprint: String)? {
        guard let regex = try? NSRegularExpression(pattern: #"(\S+) key fingerprint is:? (SHA256:\S+?)\.?\s"#),
              let match = regex.firstMatch(in: prompt, range: NSRange(prompt.startIndex..., in: prompt)),
              let type = Range(match.range(at: 1), in: prompt), let print = Range(match.range(at: 2), in: prompt) else { return nil }
        return (String(prompt[type]), String(prompt[print]))
    }

    /// "Enter passphrase for key '/path/to/key': " gives the path between the quotes.
    private static func keyPath(in prompt: String) -> String? {
        guard let first = prompt.firstIndex(of: "'"), let last = prompt.lastIndex(of: "'"), first < last else { return nil }
        return String(prompt[prompt.index(after: first)..<last])
    }
}

/// Keychain account names. A passphrase is bound to the server it was typed for, so another server's
/// crafted prompt cannot pull it out.
enum AskpassAccount {
    static func password(server: String) -> String { "password:" + server }
    static func passphrase(keyPath: String, server: String) -> String { "passphrase:\(keyPath)@\(server)" }
}

/// `user@host:port`, as the helper reports the server.
struct AskpassTarget: Equatable {
    var destination: String
    var host: String
    var port: Int

    init(label: String) {
        let colon = label.lastIndex(of: ":")
        destination = colon.map { String(label[..<$0]) } ?? label
        port = colon.flatMap { Int(label[label.index(after: $0)...]) } ?? 22
        host = destination.split(separator: "@", omittingEmptySubsequences: false).last.map(String.init) ?? destination
    }
}
#endif
