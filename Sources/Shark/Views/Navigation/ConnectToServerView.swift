import SwiftUI
import AppKit

/// Go › Connect to Server…: an address field plus recent servers. macOS does the connecting and
/// asks for credentials itself, so none are stored here.
struct ConnectToServerView: View {
    let workspace: WorkspaceState
    @State private var address = ""
    @State private var error: String?
    @State private var recents = RecentServers.all
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("Server Address:")).font(.headline)
            TextField("smb://server/share", text: $address)
                .textFieldStyle(.roundedBorder)
                .onSubmit(connect)
                .accessibilityLabel(L10n.text("Server Address:"))
            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            Text(L10n.text("Recent Servers:")).font(.subheadline).foregroundStyle(.secondary)
            List {
                ForEach(recents, id: \.self) { server in
                    HStack {
                        Text(server).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button(L10n.text("Remove"), systemImage: "xmark.circle") { RecentServers.remove(server); recents = RecentServers.all }
                            .labelStyle(.iconOnly).buttonStyle(.plain)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { address = server }
                }
            }
            .frame(height: 110)
            HStack {
                Spacer()
                Button(L10n.text("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.text("Connect"), action: connect).keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 420)
    }

    private func connect() {
        #if Sparkle
        let text = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.hasPrefix("sftp://") || !text.contains("://") {
            switch SFTPAddress.parse(address) {
            case .failure(let failure):
                error = failure.message
            case .success(let parsed):
                SavedServers.shared.remember(parsed.server, path: parsed.path ?? "")
                workspace.openServer(parsed.server, path: parsed.path)
                dismiss()
            }
            return
        }
        #endif
        switch ServerAddress.parse(address) {
        case .failure(let failure):
            error = failure.message
        case .success(let url):
            RecentServers.remember(url)
            NSWorkspace.shared.open(url)
            dismiss()
        }
    }
}
