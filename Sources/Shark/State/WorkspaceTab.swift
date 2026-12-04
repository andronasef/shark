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
    public var isSplit: Bool
    public var isPinned: Bool
    public var isLocked: Bool
    public var color: TabColor?
    public var activePane: PaneIdentifier
    public let primaryPane: NavigationState
    public let secondaryPane: NavigationState

    public init(
        id: UUID = UUID(),
        initialURL: URL? = nil,
        isSplit: Bool = false,
        isPinned: Bool = false,
        isLocked: Bool = false,
        color: TabColor? = nil
    ) {
        self.id = id
        self.isSplit = isSplit
        self.isPinned = isPinned
        self.isLocked = isLocked
        self.color = color
        self.activePane = .primary
        self.primaryPane = NavigationState(initialURL: initialURL)
        self.secondaryPane = NavigationState(initialURL: initialURL)
    }

    public var activeNavigationState: NavigationState {
        switch activePane {
        case .primary: return primaryPane
        case .secondary: return secondaryPane
        }
    }

    /// The pane's place: a virtual one (Recents, a tag, a Smart Folder) or its folder.
    private func name(of pane: NavigationState) -> String {
        pane.locationTitle ?? pane.remoteTitle ?? (pane.currentURL.lastPathComponent.isEmpty ? "Macintosh HD" : pane.currentURL.lastPathComponent)
    }

    private func place(of pane: NavigationState) -> String {
        pane.locationTitle ?? pane.editablePathText
    }

    public var title: String {
        let pName = name(of: primaryPane)
        if isSplit { return "\(pName) | \(name(of: secondaryPane))" }
        return pName
    }

    public var tooltipText: String {
        var lines: [String]
        if isSplit {
            lines = [
                "Left: \(place(of: primaryPane))",
                "Right: \(place(of: secondaryPane))"
            ]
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

    public func toggleSplit() {
        isSplit.toggle()
        if isSplit {
            // When opening secondary pane, navigate to same or related directory
            if secondaryPane.items.isEmpty {
                secondaryPane.navigateTo(primaryPane.currentURL)
            }
        } else {
            // Revert active pane to primary if secondary was active
            activePane = .primary
        }
    }

    public func toggleActivePane() {
        guard isSplit else { return }
        activePane = (activePane == .primary) ? .secondary : .primary
    }
}
