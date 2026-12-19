import Foundation

/// `horizontal` puts panes side by side (Split Right); `vertical` stacks them (Split Down).
public enum SplitAxis: String, Codable, Sendable {
    case horizontal, vertical
}

/// A tab's panes: one pane, or a row or column of layouts. Panes are compared by identity.
@MainActor
public indirect enum PaneLayout {
    case pane(NavigationState)
    case split(SplitAxis, [PaneLayout])

    /// Every pane, in reading order.
    public var panes: [NavigationState] {
        switch self {
        case .pane(let pane): [pane]
        case .split(_, let children): children.flatMap(\.panes)
        }
    }

    /// Puts `new` just after `target`: in the same row or column when it runs along `axis`, else in a new one.
    func splitting(_ target: NavigationState, axis: SplitAxis, with new: NavigationState) -> PaneLayout {
        switch self {
        case .pane(let pane):
            return pane === target ? .split(axis, [self, .pane(new)]) : self
        case .split(let own, var children):
            if own == axis, let index = children.firstIndex(where: { $0.isPane(target) }) {
                children.insert(.pane(new), at: index + 1)
                return .split(own, children)
            }
            return .split(own, children.map { $0.splitting(target, axis: axis, with: new) })
        }
    }

    /// Takes `target` out. A row left with one child becomes that child; nil when nothing is left.
    func removing(_ target: NavigationState) -> PaneLayout? {
        switch self {
        case .pane(let pane):
            return pane === target ? nil : self
        case .split(let own, let children):
            let rest = children.compactMap { $0.removing(target) }.flatMap { child -> [PaneLayout] in
                if case .split(let inner, let grandchildren) = child, inner == own { return grandchildren }
                return [child]
            }
            if rest.count <= 1 { return rest.first }
            return .split(own, rest)
        }
    }

    private func isPane(_ target: NavigationState) -> Bool {
        if case .pane(let pane) = self { return pane === target }
        return false
    }

    // MARK: - Saving

    /// The layout with each pane as its index in `panes`.
    public var shape: PaneShape {
        let order = panes
        func shape(of layout: PaneLayout) -> PaneShape {
            switch layout {
            case .pane(let pane): .pane(order.firstIndex { $0 === pane } ?? 0)
            case .split(let axis, let children): .split(axis, children.map(shape(of:)))
            }
        }
        return shape(of: self)
    }

    /// Rebuilds a layout from a saved shape; nil when it names a pane that isn't there or names one twice.
    public init?(shape: PaneShape, panes: [NavigationState]) {
        var used = Set<Int>()
        func build(_ shape: PaneShape) -> PaneLayout? {
            switch shape {
            case .pane(let index):
                guard panes.indices.contains(index), used.insert(index).inserted else { return nil }
                return .pane(panes[index])
            case .split(let axis, let children):
                let built = children.compactMap(build)
                guard !built.isEmpty, built.count == children.count else { return nil }
                return built.count == 1 ? built[0] : .split(axis, built)
            }
        }
        guard let layout = build(shape), used.count == panes.count else { return nil }
        self = layout
    }
}

/// A saved `PaneLayout`: panes are indexes into the tab's saved panes.
public indirect enum PaneShape: Codable, Equatable, Sendable {
    case pane(Int)
    case split(SplitAxis, [PaneShape])
}
