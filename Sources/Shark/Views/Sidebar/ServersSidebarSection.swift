#if Sparkle
import SwiftUI
import AppKit

/// The pure rules behind a server row: its name and whether the active pane is on it.
enum ServerRowLabel {
    /// The alias or host; `user@host` for every server whose host another saved server shares.
    static func labels(for servers: [SFTPServer]) -> [String] {
        var count: [String: Int] = [:]
        for server in servers { count[server.host, default: 0] += 1 }
        return servers.map { count[$0.host, default: 0] > 1 ? $0.destination : $0.displayName }
    }

    /// The pane is on this server, at any folder.
    static func isInside(server: SFTPServer, paneURL: URL) -> Bool {
        SFTPLocation(url: paneURL)?.server == server
    }

    /// The pane is exactly at the folder the server opens on.
    static func isSelected(server: SFTPServer, savedPath: String, paneURL: URL) -> Bool {
        guard let pane = SFTPLocation(url: paneURL), pane.server == server else { return false }
        return pane.path == SFTPLocation(server: server, path: savedPath).path
    }

    static func rowID(_ server: SFTPServer) -> String { "Servers:\(server.destination):\(server.effectivePort)" }

    /// What the fixed trailing slot of a row shows for a connection state.
    enum Slot: Equatable {
        case empty, spinner, eject
        /// Help text: the short reason.
        case warning(String)
    }

    static func slot(for state: SFTPConnections.ConnectionState) -> Slot {
        switch state {
        case .disconnected: .empty
        case .connecting: .spinner
        case .connected: .eject
        case .failed(let failure): .warning(RemoteStatePresentation(failure: failure, serverName: "").title)
        }
    }

    /// Icon and label are secondary until the server is connecting or connected.
    static func isDimmed(_ state: SFTPConnections.ConnectionState) -> Bool {
        if case .disconnected = state { true } else { false }
    }

    /// Remove from Servers: the entry, and the password and key passphrases saved for it. Nothing on the server or disk is touched.
    @MainActor
    static func forget(_ server: SFTPServer, saved: SavedServers = .shared, keychain: KeychainStore = .shared) {
        saved.remove(server)
        keychain.deleteAll(for: server)
    }
}

/// Saved servers, below Locations (or Folders) and above Tags. Flat in both sidebar styles; a server is never a tree.
struct ServersSidebarSection: View {
    let navigationState: NavigationState
    let workspace: WorkspaceState?
    @FocusState.Binding var focus: String?

    var body: some View {
        let saved = SavedServers.shared.servers
        if !saved.isEmpty {
            let labels = ServerRowLabel.labels(for: saved.map(\.server))
            SidebarSectionGroup("Servers", focus: $focus) {
                ForEach(Array(saved.enumerated()), id: \.element.id) { index, entry in
                    ServerRow(entry: entry, label: labels[index], navigationState: navigationState,
                              workspace: workspace, focus: $focus)
                }
            }
        }
    }
}

/// One saved server, in the anatomy of a volume row: 32 pt, a 22 pt icon slot, the label and a fixed 20 pt slot.
private struct ServerRow: View {
    let entry: SavedServer
    let label: String
    let navigationState: NavigationState
    let workspace: WorkspaceState?
    @FocusState.Binding var focus: String?
    @State private var isHovered = false
    @State private var ejectHovered = false

    private var rowID: String { ServerRowLabel.rowID(entry.server) }
    private var location: SFTPLocation { SFTPLocation(server: entry.server, path: entry.path) }

    var body: some View {
        let paneURL = navigationState.currentURL
        let isSelected = ServerRowLabel.isSelected(server: entry.server, savedPath: entry.path, paneURL: paneURL)
        let isInside = !isSelected && ServerRowLabel.isInside(server: entry.server, paneURL: paneURL)
        let state = SFTPConnections.shared.state(for: entry.server)
        let tint: HierarchicalShapeStyle = ServerRowLabel.isDimmed(state) ? .secondary : .primary

        HStack(spacing: 0) {
            Button { open(newTab: NSEvent.modifierFlags.contains(.command)) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "server.rack")
                        .font(.system(size: 17, weight: .regular))
                        .frame(width: 22)
                        .foregroundStyle(tint)
                        .accessibilityHidden(true)
                    Text(label)
                        .font(.system(size: 14, weight: isSelected ? .medium : .regular))
                        .foregroundStyle(tint)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                    if isInside {
                        Circle().fill(Color.accentColor.opacity(0.7)).frame(width: 5, height: 5)
                            .accessibilityLabel(L10n.text("Contains current folder"))
                    }
                }
                .frame(height: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable()
            .focusEffectDisabled()
            .focused($focus, equals: rowID)
            .onKeyPress(.space) { open(newTab: false); return .handled }
            .onKeyPress(.return) { open(newTab: false); return .handled }
            .onKeyPress(.leftArrow) { focus = "Servers:header"; return .handled }

            // Fixed width, so every label truncates at the same place whatever the state.
            slotView(for: ServerRowLabel.slot(for: state))
                .frame(width: 20, height: 20)
        }
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(isSelected ? 0.09 : isHovered || ejectHovered ? 0.045 : 0)))
        .overlay {
            if focus == rowID {
                RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 1.5)
            }
        }
        .sidebarHover { isHovered = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(location.displayPath)
        .onMiddleClick { open(newTab: true) }
        // Rows take no files, so a drop never uploads to a folder nobody saw. A held drag still opens the server.
        .dropDestination(for: URL.self) { _, _ in false } isTargeted: { targeted in
            SpringLoader.shared.target(targeted, id: rowID) { open(newTab: false) }
        }
        .contextMenu {
            Button(L10n.text("Open in New Tab"), systemImage: "plus.rectangle.on.rectangle") { open(newTab: true) }
            Divider()
            // A connect already under way is not started twice.
            Button(L10n.text("Connect"), systemImage: "bolt.horizontal") { connect() }
                .disabled(state == .connected || state == .connecting)
            if state == .connected || state == .connecting {
                Button(L10n.text("Disconnect"), systemImage: "eject") { disconnect() }
            }
            Divider()
            Button(L10n.text("Remove from Servers"), systemImage: "minus.circle") { ServerRowLabel.forget(entry.server) }
        }
    }

    @ViewBuilder
    private func slotView(for slot: ServerRowLabel.Slot) -> some View {
        switch slot {
        case .empty:
            Color.clear
        case .spinner:
            ProgressView().controlSize(.mini)
        case .eject:
            Button { disconnect() } label: {
                Image(systemName: "eject")
                    .font(.system(size: 12))
                    .foregroundStyle(ejectHovered ? .primary : .secondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sidebarHover { ejectHovered = $0 }
            .help(L10n.format("Disconnect from “%@”", L10n.literal(label)))
            .accessibilityLabel(L10n.text("Disconnect"))
        case .warning(let reason):
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(Color(nsColor: .systemOrange))
                .help(reason)
                .accessibilityLabel(reason)
        }
    }

    private func connect() {
        let server = entry.server
        // The failure shows in the row and in the pane; a cancelled sign-in is not a problem to report.
        Task { try? await SFTPConnections.shared.ensureConnected(server) }
    }

    /// A connect under way is cancelled; a live connection is closed, after asking when files are still copying.
    private func disconnect() {
        let server = entry.server
        Task {
            if SFTPConnections.shared.state(for: server) == .connecting {
                await SFTPConnections.shared.cancel(server)
            } else {
                await SFTPConnections.shared.disconnect(server)
            }
        }
    }

    /// The pane connects first, through its own remote reload.
    private func open(newTab: Bool) {
        focus = rowID
        if let workspace {
            workspace.open(location.url, from: navigationState, newTab: newTab)
        } else {
            navigationState.navigateTo(location.url)
        }
    }
}
#endif
