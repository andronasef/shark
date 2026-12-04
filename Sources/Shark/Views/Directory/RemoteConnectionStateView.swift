#if Sparkle
import SwiftUI
import AppKit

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
        RemoteStatePresentation(symbol: nil, title: L10n.format("Connecting to “%@”…", L10n.literal(serverName)),
                                message: nil, actions: [.cancel])
    }

    static func disconnected(serverName: String) -> RemoteStatePresentation {
        RemoteStatePresentation(symbol: "bolt.horizontal.circle", title: L10n.text("Disconnected"),
                                message: L10n.format("You disconnected from “%@”.", L10n.literal(serverName)),
                                actions: [.reconnect])
    }

    init(failure: RemoteFailure, serverName: String) {
        let name = L10n.literal(serverName)
        switch failure {
        case .notConnected:
            self.init(symbol: "bolt.horizontal.circle", title: L10n.text("Not Connected"),
                      message: L10n.text("Sign-in was cancelled."), actions: [.reconnect])
        case .connectionLost:
            self.init(symbol: "wifi.exclamationmark", title: L10n.text("Connection Lost"),
                      message: L10n.format("The connection to “%@” was interrupted.", name), actions: [.reconnect])
        case .signInFailed:
            self.init(symbol: "lock.slash", title: L10n.text("Couldn’t Sign In"),
                      message: L10n.text("The server rejected your login. Check your user name, password or key, then try again."),
                      actions: [.reconnect])
        case .timeout:
            self.init(symbol: "clock.badge.exclamationmark", title: L10n.text("Server Not Responding"),
                      message: L10n.format("“%@” didn’t answer in time. Check the address and your network.", name),
                      actions: [.reconnect])
        case .notFound:
            self.init(symbol: "questionmark.circle", title: L10n.text("Server Not Found"),
                      message: L10n.format("Shark couldn’t find “%@”. Check the address.", name), actions: [.reconnect])
        case .refused(let port):
            self.init(symbol: "nosign", title: L10n.text("Connection Refused"),
                      // A port is not a quantity: "%d" would print 2,222 in English locales.
                      message: L10n.format("“%@” isn’t accepting SSH connections on port %@.", name, String(port)),
                      actions: [.reconnect])
        case .hostKeyChanged(let command):
            // Reconnecting cannot succeed until the old key is removed, so there is no Reconnect.
            self.init(symbol: "exclamationmark.shield.fill", tint: .red, title: L10n.text("Host Key Changed"),
                      message: L10n.format("The key for “%@” is not the one Shark trusted before. Someone may be intercepting the connection, or the server was reinstalled. Shark won’t connect. If you know the server changed, remove the old key, then try again.", name),
                      actions: [.copyCommand, .tryAgain], command: command)
        case .permissionDenied:
            self.init(symbol: "lock.shield.fill", tint: .orange, title: L10n.text("Permission Denied"),
                      message: L10n.text("You don’t have access to this folder on the server."), actions: [.goBack, .tryAgain])
        case .folderMissing:
            self.init(symbol: "folder.badge.questionmark", title: L10n.text("Folder Not Found"),
                      message: L10n.text("This folder no longer exists on the server."), actions: [.goUp, .tryAgain])
        case .unknown(let details):
            self.init(symbol: "exclamationmark.triangle.fill", title: L10n.text("Couldn’t Connect"),
                      message: L10n.format("Something went wrong while talking to “%@”.", name),
                      actions: [.reconnect, .showDetails], details: details)
        }
    }

    private init(symbol: String?, tint: Tint = .secondary, title: String, message: String?, actions: [Action],
                 command: String? = nil, details: [String] = []) {
        self.symbol = symbol
        self.tint = tint
        self.title = title
        self.message = message
        self.actions = actions
        self.command = command
        self.details = details
    }
}

/// Same anatomy as `DirectoryErrorStateView`: centered, 12 pt apart, one clear next step.
struct RemoteConnectionStateView: View {
    let presentation: RemoteStatePresentation
    let onAction: (RemoteStatePresentation.Action) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var commandCopied = false
    @State private var showingDetails = false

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
            } else {
                ProgressView().controlSize(.large)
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
            if let command = presentation.command { commandBox(command) }
            HStack(spacing: 10) {
                ForEach(Array(presentation.actions.enumerated()), id: \.offset) { index, action in
                    button(for: action, prominent: index == 0)
                }
            }
            .padding(.top, 4)
            if showingDetails { detailsBox }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .opacity(visible ? 1 : 0)
        .onAppear {
            // Fades in over 150 ms; with Reduce Motion it just appears.
            if reduceMotion { visible = true } else { withAnimation(.easeOut(duration: 0.15)) { visible = true } }
            AccessibilityNotification.Announcement(presentation.title).post()
        }
    }

    // MARK: Pieces

    @ViewBuilder
    private func button(for action: RemoteStatePresentation.Action, prominent: Bool) -> some View {
        let label: String = switch action {
        case .reconnect: L10n.text("Reconnect")
        case .tryAgain: L10n.text("Try Again")
        case .copyCommand: commandCopied ? L10n.text("Command copied") : L10n.text("Copy Command")
        case .goBack: L10n.text("Go Back")
        case .goUp: L10n.text("Go Up")
        case .cancel: L10n.text("Cancel")
        case .showDetails: showingDetails ? L10n.text("Hide Details") : L10n.text("Show Details")
        }
        let isProminent = prominent && action != .cancel && action != .showDetails
        if isProminent {
            Button(label) { perform(action) }.buttonStyle(.borderedProminent).controlSize(.small)
        } else {
            Button(label) { perform(action) }.buttonStyle(.bordered).controlSize(.small)
        }
    }

    private func perform(_ action: RemoteStatePresentation.Action) {
        switch action {
        case .copyCommand:
            guard let command = presentation.command else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
            commandCopied = true
            Task {
                try? await Task.sleep(for: .milliseconds(1500))
                commandCopied = false
            }
        case .showDetails:
            showingDetails.toggle()
        default:
            onAction(action)
        }
    }

    private func commandBox(_ command: String) -> some View {
        Text(verbatim: command)
            .font(.system(size: 11, design: .monospaced))
            .textSelection(.enabled)
            .environment(\.layoutDirection, .leftToRight)
            .padding(12)
            .frame(maxWidth: 320, alignment: .leading)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
    }

    /// The last lines ssh printed. Untrusted: shown verbatim, never as markdown or a localized key.
    private var detailsBox: some View {
        Text(verbatim: presentation.details.suffix(5).joined(separator: "\n"))
            .font(.system(size: 11, design: .monospaced))
            .textSelection(.enabled)
            .environment(\.layoutDirection, .leftToRight)
            .padding(12)
            .frame(maxWidth: 320, alignment: .leading)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
    }
}
#endif
