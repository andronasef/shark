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

    private var rowID: String { ServerRowLabel.rowID(entry.server) }
    private var location: SFTPLocation { SFTPLocation(server: entry.server, path: entry.path) }

    var body: some View {
        let paneURL = navigationState.currentURL
        let isSelected = ServerRowLabel.isSelected(server: entry.server, savedPath: entry.path, paneURL: paneURL)
        let isInside = !isSelected && ServerRowLabel.isInside(server: entry.server, paneURL: paneURL)

        HStack(spacing: 0) {
            Button { open(newTab: NSEvent.modifierFlags.contains(.command)) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "server.rack")
                        .font(.system(size: 17, weight: .regular))
                        .frame(width: 22)
                        .foregroundStyle(.primary)
                        .accessibilityHidden(true)
                    Text(label)
                        .font(.system(size: 14, weight: isSelected ? .medium : .regular))
                        .foregroundStyle(.primary)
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
            Color.clear.frame(width: 20, height: 20)
        }
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(isSelected ? 0.09 : isHovered ? 0.045 : 0)))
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
