#if Sparkle
import SwiftUI
import AppKit

/// Shows the broker's current prompt as a sheet. Closing it any way other than a button cancels.
struct AskpassSheetModifier: ViewModifier {
    private let broker = AskpassBroker.shared

    func body(content: Content) -> some View {
        content.sheet(item: Binding(
            get: { broker.current },
            set: { if $0 == nil { broker.resolveCurrent(.cancel) } }
        )) { model in
            AskpassSheet(model: model) { broker.resolveCurrent($0) }
                .id(model.id)
        }
    }
}

struct AskpassSheet: View {
    let model: AskpassSheetModel
    let onAnswer: (AskpassSheetAnswer) -> Void

    var body: some View {
        if case .hostKey(let keyType, let fingerprint) = model.kind {
            HostKeySheet(model: model, keyType: keyType, fingerprint: fingerprint, onAnswer: onAnswer)
        } else {
            CredentialSheet(model: model, onAnswer: onAnswer)
        }
    }
}

/// Brings Shark forward when a prompt arrives while another app is active, and tells VoiceOver.
private func announce(title: String, body: String) {
    if !NSApp.isActive {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.requestUserAttention(.informationalRequest)
    }
    NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                         userInfo: [.announcement: "\(title). \(body)",
                                    .priority: NSAccessibilityPriorityLevel.high.rawValue])
}

// MARK: Credential sheet

struct CredentialSheet: View {
    let model: AskpassSheetModel
    let onAnswer: (AskpassSheetAnswer) -> Void
    @State private var secret = ""
    @State private var remember: Bool
    @FocusState private var focused: Bool

    init(model: AskpassSheetModel, onAnswer: @escaping (AskpassSheetAnswer) -> Void) {
        self.model = model
        self.onAnswer = onAnswer
        _remember = State(initialValue: model.rememberDefault)
    }

    private var symbol: String {
        switch model.kind {
        case .passphrase: "key.fill"
        case .otp: "lock.shield"
        default: "lock.fill"
        }
    }

    private var keyPath: String? {
        if case .passphrase(let path) = model.kind { return path }
        return nil
    }

    private var isCode: Bool { if case .otp = model.kind { true } else { false } }

    private var title: String {
        switch model.kind {
        case .passphrase: L10n.text("Key Passphrase Required")
        case .otp: L10n.text("Verification Required")
        default: L10n.text("Password Required")
        }
    }

    private var message: String {
        switch model.kind {
        case .passphrase:
            let name = keyPath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
            return L10n.format("Enter the passphrase for the key “%@”.", L10n.literal(name))
        case .otp:
            return L10n.format("“%@” asks for more to sign in.", L10n.literal(model.target.host))
        default:
            return L10n.format("Enter the password for “%@”.", L10n.literal(model.target.destination))
        }
    }

    private var fieldLabel: String {
        switch model.kind {
        case .passphrase: L10n.text("Passphrase")
        case .otp(let prompt): prompt
        default: L10n.text("Password")
        }
    }

    private var caption: String? {
        if model.savedSecretRejected { return L10n.text("The saved password didn’t work. Enter it again.") }
        if model.wrongSecret { return L10n.text("That didn’t work. Try again.") }
        return nil
    }

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            Image(systemName: symbol)
                .font(.system(size: 32))
                .foregroundStyle(.secondary)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if let keyPath {
                    Text(verbatim: (keyPath as NSString).abbreviatingWithTildeInPath)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                VStack(alignment: .leading, spacing: 4) {
                    // A server's own prompt is data: verbatim, never markdown or a localization key.
                    if isCode { Text(verbatim: fieldLabel).font(.system(size: 13)) } else { Text(fieldLabel).font(.system(size: 13)) }
                    SecureField("", text: $secret)
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .focused($focused)
                        .accessibilityLabel(isCode ? Text(verbatim: fieldLabel) : Text(fieldLabel))
                        .onSubmit(connect)
                    if let caption {
                        Text(caption).font(.system(size: 11)).foregroundStyle(.red)
                    }
                }
                if !isCode {
                    Toggle(L10n.text("Remember in Keychain"), isOn: $remember)
                        .font(.system(size: 13))
                }
                HStack {
                    Spacer()
                    Button(L10n.text("Cancel")) { onAnswer(.cancel) }
                        .keyboardShortcut(.cancelAction)
                    Button(L10n.text("Connect"), action: connect)
                        .keyboardShortcut(.defaultAction)
                        .disabled(secret.isEmpty)
                }
                .padding(.top, 4)
            }
        }
        .padding(16)
        .frame(width: 420)
        .onAppear {
            focused = true
            announce(title: title, body: message)
        }
        .onDisappear { secret = "" }
    }

    private func connect() {
        guard !secret.isEmpty else { return }
        onAnswer(AskpassSheetAnswer(text: secret, remember: !isCode && remember))
    }
}

// MARK: Host key sheet

struct HostKeySheet: View {
    let model: AskpassSheetModel
    let keyType: String?
    let fingerprint: String?
    let onAnswer: (AskpassSheetAnswer) -> Void

    private var host: String {
        model.target.port == 22 ? model.target.host : "\(model.target.host):\(model.target.port)"
    }

    private var message: String {
        L10n.format("Shark can’t confirm the identity of “%@”. Only continue if you trust this server.", L10n.literal(model.target.host))
    }

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            Image(systemName: "exclamationmark.shield")
                .font(.system(size: 32))
                .foregroundStyle(.secondary)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.text("Trust and connect?")).font(.system(size: 13, weight: .semibold))
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                details
                Text(L10n.text("If you trust it, Shark remembers this server and won’t ask again."))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    // Cancel answers Return as well as Esc: trusting a server is never the quick key.
                    Button(L10n.text("Cancel")) { onAnswer(.cancel) }
                        .keyboardShortcut(.defaultAction)
                    Button(L10n.text("Trust and Connect")) { onAnswer(.trust) }
                }
                .padding(.top, 4)
            }
        }
        .padding(16)
        .frame(width: 440)
        .onAppear { announce(title: L10n.text("Trust and connect?"), body: message) }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let fingerprint {
                row(L10n.text("Server")) { Text(verbatim: host).font(.system(size: 13)) }
                row(L10n.text("Fingerprint")) {
                    Text(verbatim: [keyType, fingerprint].compactMap { $0 }.joined(separator: " "))
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .environment(\.layoutDirection, .leftToRight)
                }
            } else {
                // The fingerprint could not be read, so show everything ssh said.
                Text(verbatim: model.prompt)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary))
    }

    private func row<Value: View>(_ label: String, @ViewBuilder value: () -> Value) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            value()
        }
    }
}
#endif
