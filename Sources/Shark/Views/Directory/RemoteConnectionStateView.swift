#if Sparkle
import SwiftUI

/// What a remote pane shows instead of its listing: the symbol, words and buttons of one UI-SPEC section 6 state.
struct RemoteStatePresentation: Equatable {
    enum Tint: Equatable { case secondary, red, orange }
    enum Action: Equatable { case reconnect, tryAgain, copyCommand, goBack, goUp, cancel, showDetails }

    /// nil means an indeterminate progress view instead of a symbol.
    var symbol: String?
    var tint: Tint = .secondary
    var title: String
    var message: String?
    var actions: [Action]
    /// Host Key Changed: the command the user can copy.
    var command: String?
    /// Couldn’t Connect: untrusted ssh output behind Show Details.
    var details: [String] = []

    static func connecting(serverName: String) -> RemoteStatePresentation {
        RemoteStatePresentation(failure: .connectionLost, serverName: serverName)
    }

    static func disconnected(serverName: String) -> RemoteStatePresentation {
        RemoteStatePresentation(failure: .connectionLost, serverName: serverName)
    }

    init(failure: RemoteFailure, serverName: String) {
        let name = L10n.literal(serverName)
        switch failure {
        case .refused(let port):
            self.init(symbol: "nosign", title: L10n.text("Connection Refused"),
                      message: L10n.format("“%@” isn’t accepting SSH connections on port %d.", name, port),
                      actions: [.reconnect])
        default:
            self.init(symbol: "wifi.exclamationmark", title: L10n.text("Connection Lost"),
                      message: L10n.format("The connection to “%@” was interrupted.", name),
                      actions: [.reconnect])
        }
    }

    private init(symbol: String, title: String, message: String, actions: [Action]) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.actions = actions
    }
}

/// Same anatomy as `DirectoryErrorStateView`: centered, 12 pt apart, one clear next step.
struct RemoteConnectionStateView: View {
    let presentation: RemoteStatePresentation
    let onAction: (RemoteStatePresentation.Action) -> Void

    private var tint: Color {
        switch presentation.tint {
        case .secondary: Color.secondary.opacity(0.6)
        case .red: .red
        case .orange: .orange
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            if let symbol = presentation.symbol {
                Image(systemName: symbol)
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(tint)
            }
            Text(presentation.title)
                .font(.system(size: 15, weight: .semibold))
            if let message = presentation.message {
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }
            HStack(spacing: 10) {
                ForEach(presentation.actions, id: \.self) { action in
                    switch action {
                    case .reconnect:
                        Button(L10n.text("Reconnect")) { onAction(.reconnect) }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    default:
                        EmptyView()
                    }
                }
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}
#endif
