import SwiftUI

/// A tab's panes: one pane, or rows and columns of them split as often as the user likes.
/// Every pane is drawn in one flat stack, keyed by the pane, and placed from `PanePlan`. Nested
/// split views rebuilt every pane whenever the tree changed shape, so splitting felt slow.
public struct DualPaneContainerView: View {
    @Bindable var tab: WorkspaceTab
    /// Each split's shares, keyed by `PaneLayout.splitKey`. Kept per window; a new split starts equal.
    @State private var weights: [String: [CGFloat]] = [:]

    public init(tab: WorkspaceTab) {
        self.tab = tab
    }

    public var body: some View {
        GeometryReader { geometry in
            let plan = PanePlan(tab.layout, in: CGRect(origin: .zero, size: geometry.size), weights: weights)
            let panes = tab.panes
            let hits = plan.dividers.map(PaneDividerHandle.hitRect)
            PaneFrames(frames: panes.map { plan.frames[$0.paneID] ?? .zero } + hits) {
                ForEach(panes, id: \.paneID) { pane in
                    PaneView(tab: tab, pane: pane)
                        .zIndex(tab.activeNavigationState === pane ? 1 : 0)
                }
                ForEach(plan.dividers) { divider in
                    PaneDividerHandle(divider: divider) { weights[divider.key] = $0 }
                        .zIndex(2)
                }
            }
            .coordinateSpace(name: PaneDividerHandle.space)
        }
    }
}

/// Puts each subview at its frame, in order. A ZStack would also ask every pane for its
/// alignment guides, laying each one out twice.
private struct PaneFrames: Layout {
    let frames: [CGRect]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }
}

private extension NavigationState {
    var paneID: ObjectIdentifier { ObjectIdentifier(self) }
}

/// An invisible strip over the line between two panes that drags it.
private struct PaneDividerHandle: View {
    static let space = "panes"
    /// The line widened to 8 points so it is easy to grab.
    static func hitRect(_ divider: PanePlan.Divider) -> CGRect {
        divider.axis == .horizontal ? divider.line.insetBy(dx: -4, dy: 0) : divider.line.insetBy(dx: 0, dy: -4)
    }
    let divider: PanePlan.Divider
    let onChange: ([CGFloat]) -> Void
    @State private var hovering = false
    @State private var dragStart: PanePlan.Divider?

    var body: some View {
        let horizontal = divider.axis == .horizontal
        Color.clear
            .contentShape(Rectangle())
            .onHover { inside in
                guard inside != hovering else { return }
                hovering = inside
                if inside { (horizontal ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).push() } else { NSCursor.pop() }
            }
            .onDisappear { if hovering { NSCursor.pop() } }
            .gesture(
                // The plan is rebuilt on every change, so the drag starts from the weights it began with.
                DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
                    .onChanged { value in
                        let delta = horizontal ? value.location.x - value.startLocation.x : value.location.y - value.startLocation.y
                        let start = dragStart ?? divider
                        if dragStart == nil { dragStart = divider }
                        onChange(start.dragged(by: delta))
                    }
                    .onEnded { _ in dragStart = nil }
            )
    }

}

private struct PaneView: View {
    let tab: WorkspaceTab
    let pane: NavigationState
    @Environment(WorkspaceState.self) private var workspace: WorkspaceState?

    var body: some View {
        let isActive = tab.activeNavigationState === pane
        let accent = ThemeStore.shared.accent
        let split = tab.isSplit
        VStack(spacing: 0) {
            if split {
                header(isActive: isActive, accent: accent)
                Divider()
            }
            DirectoryView(navigationState: pane)
                .contentShape(Rectangle())
        }
        .onPaneInteraction(isActive: isActive && workspace?.sidebarHasKeyboardFocus != true) { focus() }
        // The active pane glows so you always know where you are.
        .overlay {
            if split {
                Rectangle()
                    .strokeBorder(isActive ? accent : Color(nsColor: .separatorColor), lineWidth: isActive ? 2 : 0.5)
                    .shadow(color: isActive ? accent.opacity(0.55) : .clear, radius: 6)
                    .allowsHitTesting(false)
            }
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
