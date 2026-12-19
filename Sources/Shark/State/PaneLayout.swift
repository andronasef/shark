import CoreGraphics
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

/// Where each pane and each divider goes for a layout drawn in `rect`. Panes are drawn flat, not
/// nested in split views, so splitting or closing one never rebuilds the others.
@MainActor
struct PanePlan {
    struct Divider: Identifiable {
        /// The split this divider belongs to; its weights are stored under this key.
        let key: String
        let axis: SplitAxis
        /// Sits between child `index` and `index + 1`.
        let index: Int
        /// The line's rectangle, zero thick along the axis.
        let line: CGRect
        /// The split's length along the axis, its weights and each child's minimum length.
        let length: CGFloat
        let weights: [CGFloat]
        let minimums: [CGFloat]
        var id: String { "\(key)#\(index)" }

        /// Weights after dragging this divider by `delta` points, keeping both neighbours at their minimum.
        func dragged(by delta: CGFloat) -> [CGFloat] {
            let total = weights.reduce(0, +)
            guard length > 0, total > 0 else { return weights }
            let perPoint = total / length
            let pair = weights[index] + weights[index + 1]
            let low = minimums[index] * perPoint, high = pair - minimums[index + 1] * perPoint
            guard low <= high else { return weights }
            var result = weights
            result[index] = min(max(weights[index] + delta * perPoint, low), high)
            result[index + 1] = pair - result[index]
            return result
        }
    }

    private(set) var frames: [ObjectIdentifier: CGRect] = [:]
    private(set) var dividers: [Divider] = []

    /// `weights` maps a split's key to its children's shares; a missing or stale entry means equal shares.
    init(_ layout: PaneLayout, in rect: CGRect, weights: [String: [CGFloat]]) {
        place(layout, in: rect, weights: weights)
    }

    private mutating func place(_ node: PaneLayout, in rect: CGRect, weights: [String: [CGFloat]]) {
        guard case .split(let axis, let children) = node else {
            frames[node.id] = rect
            return
        }
        let key = node.splitKey
        var shares = weights[key] ?? []
        if shares.count != children.count { shares = Array(repeating: 1, count: children.count) }
        let total = shares.reduce(0, +)
        let horizontal = axis == .horizontal
        let length = horizontal ? rect.width : rect.height
        var start = horizontal ? rect.minX : rect.minY
        let end = horizontal ? rect.maxX : rect.maxY
        for (index, child) in children.enumerated() {
            let isLast = index == children.count - 1
            let size = isLast ? end - start : (length * shares[index] / total).rounded()
            let childRect = horizontal
                ? CGRect(x: start, y: rect.minY, width: size, height: rect.height)
                : CGRect(x: rect.minX, y: start, width: rect.width, height: size)
            place(child, in: childRect, weights: weights)
            start += size
            if !isLast {
                let line = horizontal
                    ? CGRect(x: start, y: rect.minY, width: 0, height: rect.height)
                    : CGRect(x: rect.minX, y: start, width: rect.width, height: 0)
                dividers.append(Divider(key: key, axis: axis, index: index, line: line, length: length, weights: shares,
                                        minimums: children.map { horizontal ? $0.minSize.width : $0.minSize.height }))
            }
        }
    }
}

extension PaneLayout {
    /// Stable among siblings: no pane is in two of them.
    var id: ObjectIdentifier { ObjectIdentifier(panes[0]) }

    /// Names a split by its children, so adding or removing a child starts it over at equal shares.
    var splitKey: String {
        guard case .split(let axis, let children) = self else { return "" }
        return axis.rawValue + children.map { "\($0.id.hashValue)" }.joined(separator: ",")
    }

    /// The smallest size its panes can be drawn at: each pane at least 200 × 160 points.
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
