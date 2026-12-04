import AppKit
import SwiftUI

struct TerminalMenuItems: View {
    let url: URL
    let workspace: WorkspaceState?
    let source: NavigationState
    /// A remote file opens its parent folder; local URLs resolve this themselves.
    var isFolder = true

    var body: some View {
        #if Sparkle
        if url.scheme == "sftp" {
            // One item: the server shell is the embedded terminal, over the open connection.
            if let workspace {
                Button(L10n.text("Open in Terminal"), systemImage: "terminal") {
                    Task {
                        do { try await workspace.openRemoteTerminal(at: url, isFolder: isFolder, from: source) }
                        catch SFTPError.cancelledByUser {}
                        catch { NSAlert(error: error).runModal() }
                    }
                }
            }
        } else {
            localItems
        }
        #else
        localItems
        #endif
    }

    @ViewBuilder private var localItems: some View {
        Button(L10n.text("Open in Terminal"), systemImage: "terminal") {
            Task {
                do { try await TerminalOpener.shared.open(at: url) }
                catch { NSAlert(error: error).runModal() }
            }
        }
        if let workspace {
            Button(L10n.text("Open in Embedded Terminal"), systemImage: "rectangle.bottomthird.inset.filled") {
                do { try workspace.openEmbeddedTerminal(at: url, from: source) }
                catch { NSAlert(error: error).runModal() }
            }
        }
    }
}
