import SwiftUI
import AppKit

/// Go › Connect to Server…: an address field plus suggestions. macOS mounts smb, afp and nfs servers and
/// asks for credentials itself. In the direct-download build an sftp://, user@host or ssh-config alias
/// address opens a tab on the server instead. No credential is stored either way.
struct ConnectToServerView: View {
    let workspace: WorkspaceState
    @State private var address = ""
    @State private var error: String?
    @State private var note: String?
    @State private var recents = RecentServers.all
    @State private var selection: String?
    @FocusState private var listFocused: Bool
    @Environment(\.dismiss) private var dismiss
    #if Sparkle
    @State private var sshHosts = SSHConfigHosts.load()
    private var saved: SavedServers { SavedServers.shared }
    #endif

    /// One suggestion. `fill` is what a click copies into the address field.
    private struct Row: Identifiable {
        enum Kind {
            #if Sparkle
            case saved(SFTPServer)
            #endif
            case mount(String), alias
        }
        let id: String
        let title: String
        let fill: String
        let symbol: String
        let kind: Kind
    }

    private var recentRows: [Row] {
        var rows: [Row] = []
        #if Sparkle
        rows += saved.servers.map {
            Row(id: "saved:" + $0.address, title: $0.address.replacingOccurrences(of: "sftp://", with: ""),
                fill: $0.address, symbol: "server.rack", kind: .saved($0.server))
        }
        #endif
        rows += recents.map {
            Row(id: "mount:" + $0, title: $0, fill: $0, symbol: "externaldrive.connected.to.line.below", kind: .mount($0))
        }
        return rows.filter(matches)
    }

    private var hostRows: [Row] {
        #if Sparkle
        // A host that is already a saved server is not repeated.
        let known = Set(saved.servers.map(\.server.destination))
        return sshHosts.filter { !known.contains($0) }
            .map { Row(id: "alias:" + $0, title: $0, fill: $0, symbol: "server.rack", kind: .alias) }
            .filter(matches)
        #else
        return []
        #endif
    }

    /// Case-insensitive contains, on the name or on the address a click copied into the field.
    private func matches(_ row: Row) -> Bool {
        let query = address.trimmingCharacters(in: .whitespaces)
        return query.isEmpty || row.title.localizedCaseInsensitiveContains(query) || row.fill.localizedCaseInsensitiveContains(query)
    }

    private var placeholder: String {
        #if Sparkle
        L10n.text("sftp://user@host/folder or smb://server/share")
        #else
        "smb://server/share"
        #endif
    }

    var body: some View {
        let recentRows = recentRows, hostRows = hostRows
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("Server Address:")).font(.headline)
            TextField(placeholder, text: $address)
                .textFieldStyle(.roundedBorder)
                .onSubmit(connect)
                .accessibilityLabel(L10n.text("Server Address:"))
                .onKeyPress(.downArrow) {
                    guard let first = (recentRows + hostRows).first else { return .ignored }
                    selection = first.id
                    listFocused = true
                    return .handled
                }
            if let error {
                Text(error).font(.system(size: 11)).foregroundStyle(.red)
            } else if let note {
                Text(note).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            List(selection: $selection) {
                if !recentRows.isEmpty {
                    Section(L10n.text("Recent Servers:")) { ForEach(recentRows) { rowView($0) } }
                }
                if !hostRows.isEmpty {
                    Section(L10n.text("SSH Config Hosts:")) { ForEach(hostRows) { rowView($0) } }
                }
            }
            .focused($listFocused)
            .frame(height: 176)
            .overlay {
                if recentRows.isEmpty && hostRows.isEmpty {
                    Text(L10n.text("No recent servers")).font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            HStack {
                Spacer()
                Button(L10n.text("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.text("Connect"), action: connect).keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 480)
    }

    private func rowView(_ row: Row) -> some View {
        HStack(spacing: 8) {
            Image(systemName: row.symbol).frame(width: 16).foregroundStyle(.secondary)
            Text(row.title).lineLimit(1).truncationMode(.middle)
            Spacer()
            if case .alias = row.kind {} else {
                Button(L10n.text("Remove"), systemImage: "xmark.circle") { remove(row) }
                    .labelStyle(.iconOnly).buttonStyle(.plain)
                    .accessibilityHint(L10n.text("Forget this server"))
            }
        }
        .frame(height: 24)
        .contentShape(Rectangle())
        .tag(row.id)
        // The double-click handler goes first so the single click does not swallow it.
        .onTapGesture(count: 2) { fill(row); connect() }
        .onTapGesture { fill(row) }
    }

    private func fill(_ row: Row) {
        selection = row.id
        address = row.fill
        error = nil
        note = nil
    }

    private func remove(_ row: Row) {
        switch row.kind {
        #if Sparkle
        case .saved(let server):
            ServerRowLabel.forget(server, saved: saved)
        #endif
        case .mount(let text):
            RecentServers.remove(text)
            recents = RecentServers.all
        case .alias:
            break
        }
    }

    private func connect() {
        // Return on a highlighted suggestion connects to it, not to whatever is typed above.
        if listFocused, let row = (recentRows + hostRows).first(where: { $0.id == selection }) { fill(row) }
        #if Sparkle
        let text = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.hasPrefix("sftp://") || !text.contains("://") {
            switch SFTPAddress.parse(address) {
            case .failure(let failure):
                note = nil
                error = failure.message
            case .success(let parsed):
                if parsed.droppedPassword {
                    address = SavedServer(server: parsed.server, path: parsed.path ?? "").address
                    note = L10n.text("Passwords in the address are ignored. Shark asks for it when you connect.")
                }
                saved.remember(parsed.server, path: parsed.path ?? "")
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
