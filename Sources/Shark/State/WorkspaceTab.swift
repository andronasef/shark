import Foundation
import Observation

public enum PaneIdentifier: String, CaseIterable, Codable, Sendable {
    case primary
    case secondary
}

public enum TabColor: String, Codable, CaseIterable, Sendable {
    case red
    case orange
    case yellow
    case green
    case blue
    case purple
    case gray
}

@Observable
@MainActor
public final class WorkspaceTab: Identifiable {
    public let id: UUID
    public var isPinned: Bool
    public var isLocked: Bool
    public var color: TabColor?
    /// The tab's panes, split right and down as often as the user likes.
    public private(set) var layout: PaneLayout
    /// The pane that file actions, the toolbar and the keyboard act on.
    public var activeNavigationState: NavigationState
    /// The second pane F3 brings back: it keeps its folder while the split is closed, as before multi-split.
    private let spare: NavigationState

    public init(
        id: UUID = UUID(),
        initialURL: URL? = nil,
        isSplit: Bool = false,
        isPinned: Bool = false,
        isLocked: Bool = false,
        color: TabColor? = nil
    ) {
        self.id = id
        self.isPinned = isPinned
        self.isLocked = isLocked
        self.color = color
        let primary = NavigationState(initialURL: initialURL)
        spare = NavigationState(initialURL: initialURL)
        layout = isSplit ? .split(.horizontal, [.pane(primary), .pane(spare)]) : .pane(primary)
        activeNavigationState = primary
    }

    public var panes: [NavigationState] { layout.panes }

    /// The first pane in reading order.
    public var primaryPane: NavigationState { panes[0] }

    /// The second pane, or the one F3 would bring back.
    public var secondaryPane: NavigationState {
        let panes = panes
        return panes.count > 1 ? panes[1] : spare
    }

    public var isSplit: Bool {
        get { panes.count > 1 }
        set {
            guard newValue != isSplit else { return }
            if newValue {
                // The spare is already the one pane left when the first was closed: open a fresh one beside it.
                guard !panes.contains(where: { $0 === spare }) else {
                    let active = activeNavigationState
                    split(primaryPane, axis: .horizontal)
                    activeNavigationState = active
                    return
                }
                layout = .split(.horizontal, [layout, .pane(spare)])
            } else {
                layout = .pane(primaryPane)
                activeNavigationState = primaryPane
            }
        }
    }

    /// Which of the first two panes is active; `.secondary` for any pane after the first.
    public var activePane: PaneIdentifier {
        get { activeNavigationState === primaryPane ? .primary : .secondary }
        set {
            // Never the hidden spare: the toolbar and file commands would act on a folder nobody can see.
            guard newValue == .primary || isSplit else { return }
            activeNavigationState = newValue == .primary ? primaryPane : secondaryPane
        }
    }

    public func contains(_ pane: NavigationState) -> Bool {
        panes.contains { $0 === pane }
    }

    /// The pane's place: a virtual one (Recents, a tag, a Smart Folder) or its folder.
    func name(of pane: NavigationState) -> String {
        pane.locationTitle ?? pane.remoteTitle ?? (pane.currentURL.lastPathComponent.isEmpty ? "Macintosh HD" : pane.currentURL.lastPathComponent)
    }

    private func place(of pane: NavigationState) -> String {
        pane.locationTitle ?? pane.editablePathText
    }

    public var title: String {
        panes.map(name(of:)).joined(separator: " | ")
    }

    public var tooltipText: String {
        let panes = panes
        var lines: [String]
        if panes.count == 2, case .split(.horizontal, _) = layout {
            lines = ["Left: \(place(of: panes[0]))", "Right: \(place(of: panes[1]))"]
        } else if panes.count > 1 {
            lines = panes.map(place(of:))
        } else {
            lines = [place(of: activeNavigationState)]
        }
        if isPinned {
            lines.insert(title, at: 0)
        }
        if isLocked {
            lines.append("Locked")
        }
        return lines.joined(separator: "\n")
    }

    /// F3: opens the second pane beside the first, or closes every pane but the first.
    public func toggleSplit() {
        if isSplit {
            isSplit = false
        } else {
            if spare.items.isEmpty {
                spare.navigateTo(primaryPane.currentURL)
            }
            isSplit = true
        }
    }

    /// Opens a new pane at the same folder beside `pane` (or below it), and makes it active.
    @discardableResult
    public func split(_ pane: NavigationState? = nil, axis: SplitAxis) -> NavigationState {
        let source = pane ?? activeNavigationState
        let new = NavigationState(initialURL: source.currentURL)
        new.lastRecordedVisit = source.currentURL
        new.withoutRemembering {
            new.viewMode = source.viewMode
            new.sortField = source.sortField
            new.sortAscending = source.sortAscending
            new.showHiddenFiles = source.showHiddenFiles
            new.iconSize = source.iconSize
        }
        layout = layout.splitting(source, axis: axis, with: new)
        activeNavigationState = new
        return new
    }

    /// Closes `pane` unless it is the last one; the pane before it (or the first) becomes active.
    public func close(_ pane: NavigationState? = nil) {
        let target = pane ?? activeNavigationState
        let order = panes
        guard order.count > 1, let index = order.firstIndex(where: { $0 === target }),
              let rest = layout.removing(target) else { return }
        layout = rest
        if activeNavigationState === target {
            activeNavigationState = rest.panes[max(index - 1, 0)]
        }
    }

    /// Moves focus to the next pane, wrapping around.
    public func toggleActivePane() {
        let order = panes
        guard order.count > 1 else { return }
        let index = order.firstIndex { $0 === activeNavigationState } ?? -1
        activeNavigationState = order[(index + 1) % order.count]
    }

    /// Restores a saved layout. Returns false, changing nothing, when the shape doesn't fit `panes`.
    @discardableResult
    func restore(_ shape: PaneShape, panes: [NavigationState], activeIndex: Int) -> Bool {
        guard let restored = PaneLayout(shape: shape, panes: panes) else { return false }
        layout = restored
        activeNavigationState = panes.indices.contains(activeIndex) ? panes[activeIndex] : panes[0]
        return true
    }
}
