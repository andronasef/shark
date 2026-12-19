import SwiftUI
import AppKit

extension TabColor {
    public var swiftUIColor: Color {
        switch self {
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .blue: return .blue
        case .purple: return .purple
        case .gray: return .gray
        }
    }

    public var displayName: String {
        L10n.text(rawValue.capitalized)
    }
}

/// The single drop target on a tab. A tab drag reorders the strip live as the pointer enters
/// other tabs; a file drag only spring-loads the tab (files are not dropped onto a tab, like
/// Finder); text dragged in from another app is refused.
public struct TabDropDelegate: DropDelegate {
    let targetTab: WorkspaceTab
    let workspace: WorkspaceState
    @Binding var draggedTabID: UUID?

    public init(targetTab: WorkspaceTab, workspace: WorkspaceState, draggedTabID: Binding<UUID?>) {
        self.targetTab = targetTab
        self.workspace = workspace
        self._draggedTabID = draggedTabID
    }

    private func isFileDrag(_ info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [.fileURL])
    }

    public func validateDrop(info: DropInfo) -> Bool {
        isFileDrag(info) || draggedTabID != nil
    }

    @MainActor
    public func dropEntered(info: DropInfo) {
        if isFileDrag(info) {
            SpringLoader.shared.target(true, id: targetTab.id) { workspace.selectTab(id: targetTab.id) }
            return
        }
        guard let sourceID = draggedTabID, sourceID != targetTab.id,
              let sourceIndex = workspace.tabs.firstIndex(where: { $0.id == sourceID }),
              let targetIndex = workspace.tabs.firstIndex(where: { $0.id == targetTab.id }) else { return }
        // Take the target's place: moving right the insertion slot is after the target.
        workspace.moveTab(id: sourceID, to: sourceIndex < targetIndex ? targetIndex + 1 : targetIndex)
    }

    public func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: isFileDrag(info) ? .forbidden : .move)
    }

    @MainActor
    public func dropExited(info: DropInfo) {
        SpringLoader.shared.target(false, id: targetTab.id) {}
    }

    @MainActor
    public func performDrop(info: DropInfo) -> Bool {
        SpringLoader.shared.target(false, id: targetTab.id) {}
        draggedTabID = nil
        return !isFileDrag(info)
    }
}

public struct TabItemView: View {
    let tab: WorkspaceTab
    let width: CGFloat?
    let isActive: Bool
    let workspace: WorkspaceState
    @Binding var draggedTabID: UUID?

    @State private var isHovered = false
    @State private var isCloseHovered = false
    @State private var pinnedIcon: NSImage?

    public init(
        tab: WorkspaceTab,
        width: CGFloat? = nil,
        isActive: Bool,
        workspace: WorkspaceState,
        draggedTabID: Binding<UUID?>
    ) {
        self.tab = tab
        self.width = width
        self.isActive = isActive
        self.workspace = workspace
        self._draggedTabID = draggedTabID
    }

    public var body: some View {
        Group {
            if tab.isPinned {
                pinnedTabBody
            } else {
                unpinnedTabBody
            }
        }
        .task(id: "\(tab.isPinned)|\(tab.activeNavigationState.currentURL.path)|\(tab.activeNavigationState.locationTitle ?? "")") {
            let nav = tab.activeNavigationState
            if !tab.isPinned {
                pinnedIcon = nil
            } else if let title = nav.locationTitle {
                pinnedIcon = NSImage(systemSymbolName: nav.locationSymbol, accessibilityDescription: title)
            } else if !nav.currentURL.isFileURL {
                pinnedIcon = NSWorkspace.shared.icon(for: .folder)
            } else {
                pinnedIcon = NSWorkspace.shared.icon(forFile: nav.currentURL.path)
            }
        }
        .frame(height: 28)
        .contentShape(Rectangle())
        .onTapGesture {
            workspace.selectTab(id: tab.id)
        }
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            if MouseSetting.tabDoubleClickPin.isEnabled { workspace.togglePin(id: tab.id) }
        })
        .onMiddleClick {
            workspace.closeTab(id: tab.id)
        }
        .onHover { hovering in
            isHovered = hovering
        }
        .help(tab.tooltipText)
        .contextMenu {
            tabContextMenu
        }
        .onDrag {
            draggedTabID = tab.id
            let id = tab.id
            // ponytail: SwiftUI's onDrag has no end callback on macOS 14, so poll the mouse button at 10 Hz during a tab drag; use a drag-end callback once the minimum macOS has one.
            Task { @MainActor in
                while NSEvent.pressedMouseButtons & 1 != 0 { try? await Task.sleep(for: .milliseconds(100)) }
                if draggedTabID == id { draggedTabID = nil }
            }
            return NSItemProvider(object: tab.id.uuidString as NSString)
        }
        .onDrop(of: [.fileURL, .plainText], delegate: TabDropDelegate(targetTab: tab, workspace: workspace, draggedTabID: $draggedTabID))
    }

    // MARK: - Pinned Tab

    private var pinnedTabBody: some View {
        ZStack {
            ZStack(alignment: .bottomTrailing) {
                Image(nsImage: pinnedIcon ?? NSImage())
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 14, height: 14)

                if let tabColor = tab.color {
                    Circle()
                        .fill(tabColor.swiftUIColor)
                        .frame(width: 8, height: 8)
                        .overlay(
                            Circle()
                                .stroke(Color(nsColor: .controlBackgroundColor), lineWidth: 1)
                        )
                        .offset(x: 4, y: 4)
                }
            }
        }
        .frame(width: 40, height: 28)
        .finderGlass(isSelected: isActive, interactive: false)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color(nsColor: .separatorColor))
                .frame(width: 0.5)
        }
    }

    // MARK: - Unpinned Tab

    private var unpinnedTabBody: some View {
        HStack(spacing: 0) {
            // Leading Close Slot (20pt)
            ZStack {
                if isHovered || isCloseHovered {
                    Button {
                        workspace.closeTab(id: tab.id)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(isCloseHovered ? Color.primary : Color.secondary)
                            .frame(width: 20, height: 20)
                            .background(
                                Circle()
                                    .fill(isCloseHovered ? Color.primary.opacity(0.12) : Color.clear)
                            )
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .onHover { isCloseHovered = $0 }
                }
            }
            .frame(width: 20, height: 20)
            .padding(.leading, 8)

            Spacer(minLength: 4)

            // Centered Group
            HStack(spacing: 4) {
                if let tabColor = tab.color {
                    Circle()
                        .fill(tabColor.swiftUIColor)
                        .frame(width: 8, height: 8)
                }

                Text(tab.title)
                    .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                    .foregroundStyle(isActive ? Color.primary : Color.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if tab.isLocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 4)

            // Trailing Balance Slot (20pt) to optically center title
            Color.clear
                .frame(width: 20, height: 20)
                .padding(.trailing, 8)
        }
        .frame(width: width, height: 28)
        .finderGlass(isSelected: true, interactive: false, enabled: isActive)
    }

    // MARK: - Context Menu

    @ViewBuilder
    private var tabContextMenu: some View {
        Button(L10n.text("New Tab"), systemImage: "plus.square") {
            workspace.newTab(placement: .afterActive)
        }

        Button(L10n.text("Duplicate Tab"), systemImage: "plus.square.on.square") {
            workspace.duplicateTab(id: tab.id)
        }

        Button(tab.isPinned ? L10n.text("Unpin Tab") : L10n.text("Pin Tab"), systemImage: tab.isPinned ? "pin.slash" : "pin") {
            workspace.togglePin(id: tab.id)
        }

        Button(tab.isLocked ? L10n.text("Unlock Tab") : L10n.text("Lock Tab"), systemImage: tab.isLocked ? "lock.open" : "lock") {
            workspace.toggleLock(id: tab.id)
        }

        Menu(L10n.text("Colour"), systemImage: "paintpalette") {
            Button(L10n.text("None")) {
                workspace.setColor(nil, for: tab.id)
            }
            Divider()
            ForEach(TabColor.allCases, id: \.self) { color in
                Button {
                    workspace.setColor(color, for: tab.id)
                } label: {
                    HStack {
                        Text(color.displayName)
                        if tab.color == color {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        }

        Divider()

        Button(L10n.text("Copy Path"), systemImage: "link") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(tab.activeNavigationState.currentURL.path, forType: .string)
        }

        Divider()

        Button(L10n.text("Close Tab"), systemImage: "xmark") {
            workspace.closeTab(id: tab.id)
        }

        Button(L10n.text("Close Other Tabs"), systemImage: "xmark.square") {
            workspace.closeOtherTabs(id: tab.id)
        }

        Button(L10n.text("Close Tabs to the Right"), systemImage: "arrow.right.to.line") {
            workspace.closeTabsToRight(id: tab.id)
        }

        Button(L10n.text("Reopen Closed Tab"), systemImage: "arrow.uturn.backward") {
            workspace.reopenClosedTab()
        }
        .disabled(workspace.closedTabs.isEmpty)
    }
}
