import SwiftUI

/// A tab's panes: one pane, or rows and columns of them split as often as the user likes.
public struct DualPaneContainerView: View {
    @Bindable var tab: WorkspaceTab

    public init(tab: WorkspaceTab) {
        self.tab = tab
    }

    public var body: some View {
        PaneNodeView(tab: tab, node: tab.layout)
    }
}

private struct PaneNodeView: View {
    let tab: WorkspaceTab
    let node: PaneLayout

    var body: some View {
        switch node {
        case .pane(let pane):
            PaneView(tab: tab, pane: pane)
        case .split(.horizontal, let children):
            HSplitView {
                ForEach(children, id: \.id) { child in
                    PaneNodeView(tab: tab, node: child).frame(minWidth: child.minSize.width, minHeight: child.minSize.height)
                }
            }
        case .split(.vertical, let children):
            VSplitView {
                ForEach(children, id: \.id) { child in
                    PaneNodeView(tab: tab, node: child).frame(minWidth: child.minSize.width, minHeight: child.minSize.height)
                }
            }
        }
    }
}

extension PaneLayout {
    /// Stable among siblings: no pane is in two of them.
    var id: ObjectIdentifier { ObjectIdentifier(panes[0]) }

    /// Split views don't pass a nested split's minimum up, so each child asks for what its panes need.
    var minSize: CGSize {
        switch self {
        case .pane: return CGSize(width: 200, height: 160)
        case .split(let axis, let children):
            let sizes = children.map(\.minSize)
            return axis == .horizontal
                ? CGSize(width: sizes.map(\.width).reduce(0, +), height: sizes.map(\.height).max() ?? 0)
                : CGSize(width: sizes.map(\.width).max() ?? 0, height: sizes.map(\.height).reduce(0, +))
        }
    }
}

private struct PaneView: View {
    let tab: WorkspaceTab
    let pane: NavigationState
    @Environment(WorkspaceState.self) private var workspace: WorkspaceState?

    var body: some View {
        let isActive = tab.activeNavigationState === pane
        let accent = ThemeStore.shared.accent
        if !tab.isSplit {
            DirectoryView(navigationState: pane)
                .contentShape(Rectangle())
                .onPaneInteraction(isActive: isActive && workspace?.sidebarHasKeyboardFocus != true) { focus() }
        } else {
            VStack(spacing: 0) {
                header(isActive: isActive, accent: accent)
                Divider()
                DirectoryView(navigationState: pane)
                    .contentShape(Rectangle())
            }
            .frame(minWidth: 200, minHeight: 160)
            .onPaneInteraction(isActive: isActive && workspace?.sidebarHasKeyboardFocus != true) { focus() }
            // The active pane glows so you always know where you are.
            .overlay {
                Rectangle()
                    .strokeBorder(isActive ? accent : Color(nsColor: .separatorColor), lineWidth: isActive ? 2 : 0.5)
                    .shadow(color: isActive ? accent.opacity(0.55) : .clear, radius: 6)
                    .allowsHitTesting(false)
            }
            .zIndex(isActive ? 1 : 0)
        }
    }

    private func focus() {
        workspace?.sidebarHasKeyboardFocus = false
        tab.activeNavigationState = pane
    }

    private func header(isActive: Bool, accent: Color) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(isActive ? accent : Color.secondary.opacity(0.4))
                .frame(width: 8, height: 8)
            Text(tab.name(of: pane))
                .font(.system(size: 11, weight: isActive ? .semibold : .regular))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            headerButton("rectangle.split.2x1", help: "Split Right") { tab.split(pane, axis: .horizontal) }
            headerButton("rectangle.split.1x2", help: "Split Down") { tab.split(pane, axis: .vertical) }
            headerButton("xmark", help: "Close Pane") { tab.close(pane) }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(isActive ? accent.opacity(0.14) : (ThemeStore.shared.theme?.paneHeaderColor ?? Color(nsColor: .controlBackgroundColor).opacity(0.6)))
    }

    private func headerButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L10n.text(help))
        .accessibilityLabel(L10n.text(help))
    }
}
