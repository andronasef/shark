import SwiftUI

/// The eject button at the end of a mounted volume's sidebar row.
struct SidebarEjectButton: View {
    let name: String
    let url: URL
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        let ejecting = VolumeEjectService.shared.ejecting.contains(url.standardizedFileURL)
        Button(action: action) {
            Group {
                if ejecting {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "eject")
                        .font(.system(size: 12))
                        .foregroundStyle(isHovered ? .primary : .secondary)
                }
            }
            .frame(width: 20, height: 20)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(ejecting)
        .sidebarHover { isHovered = $0 }
        .help(L10n.format("Eject “%@”", L10n.literal(name)))
        .accessibilityLabel(L10n.format("Eject “%@”", L10n.literal(name)))
    }
}
