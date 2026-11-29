import SwiftUI

/// Sidebar hover from one pointer location matched against row frames, both in the same SwiftUI
/// space the rows are drawn in. Per-row tracking areas landed about a toolbar height away from the
/// drawn rows on macOS 27 (GitHub #2), so no row asks AppKit whether the pointer is over it.
@MainActor @Observable
final class SidebarHoverTracker {
    static let space = "sidebarHover"

    @ObservationIgnored private var frames: [UUID: CGRect] = [:]
    @ObservationIgnored private var location: CGPoint?
    private(set) var hovered: UUID?

    func setLocation(_ point: CGPoint?) {
        location = point
        resolve()
    }

    func setFrame(_ frame: CGRect?, for id: UUID) {
        frames[id] = frame
        resolve()
    }

    private func resolve() {
        // The smallest frame wins, so a row inside a larger hover area still lights up alone.
        let hit = location.flatMap { point in
            frames.filter { $0.value.contains(point) }.min { $0.value.width * $0.value.height < $1.value.width * $1.value.height }?.key
        }
        if hit != hovered { hovered = hit }
    }
}

private struct SidebarHover: ViewModifier {
    @Environment(SidebarHoverTracker.self) private var tracker: SidebarHoverTracker?
    @State private var id = UUID()
    let perform: (Bool) -> Void

    func body(content: Content) -> some View {
        if let tracker {
            content
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(SidebarHoverTracker.space)) } action: {
                    tracker.setFrame($0, for: id)
                }
                .onDisappear { tracker.setFrame(nil, for: id) }
                .onChange(of: tracker.hovered == id) { _, hovering in perform(hovering) }
        } else {
            content.onHover(perform: perform)
        }
    }
}

extension View {
    /// `onHover` for sidebar rows: driven by the sidebar's tracker when there is one, else plain `onHover`.
    func sidebarHover(perform: @escaping (Bool) -> Void) -> some View {
        modifier(SidebarHover(perform: perform))
    }

    /// Installs the sidebar's hover tracker on a container (the sidebar scroll view).
    func sidebarHoverTracking(_ tracker: SidebarHoverTracker) -> some View {
        // The hover sits inside the named space so `.named` resolves to this same view.
        onContinuousHover(coordinateSpace: .named(SidebarHoverTracker.space)) { phase in
            switch phase {
            case .active(let point): tracker.setLocation(point)
            case .ended: tracker.setLocation(nil)
            }
        }
        .coordinateSpace(name: SidebarHoverTracker.space)
        .environment(tracker)
    }
}
