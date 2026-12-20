import SwiftUI
import UniformTypeIdentifiers

/// The folder as a treemap: every item is a tile whose area is its size. Folders appear once they are measured.
struct DiskUsageView: View {
    @Bindable var navigationState: NavigationState
    @Environment(WorkspaceState.self) private var workspace: WorkspaceState?
    let onActivate: (FileItem) -> Void
    let contextMenuBuilder: (FileItem) -> AnyView
    @State private var clicks = DoubleClickTracker()
    /// Folders this view asked to measure and has not withdrawn.
    @State private var requested: Set<URL> = []
    private let sizes = FolderSizeCalculator.shared

    init(navigationState: NavigationState, onActivate: @escaping (FileItem) -> Void, @ViewBuilder contextMenu: @escaping (FileItem) -> some View) {
        self.navigationState = navigationState
        self.onActivate = onActivate
        self.contextMenuBuilder = { item in AnyView(DeferredMenu { contextMenu(item) }) }
    }

    var body: some View {
        let items = navigationState.filteredAndSortedItems
        let bytes = items.map(size(of:))
        let measuring = items.indices.filter { items[$0].isDirectory && bytes[$0] == nil && sizes.isCalculating(url: items[$0].url) }.count
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(ByteCountFormatter.string(fromByteCount: bytes.reduce(0) { $0 + ($1 ?? 0) }, countStyle: .file))
                    .font(.system(size: 13, weight: .semibold))
                if measuring > 0 {
                    ProgressView().controlSize(.small)
                    Text(L10n.format("Measuring %d folders…", measuring))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(height: 28)

            GeometryReader { geo in
                let rects = Treemap.layout(bytes.map { Double($0 ?? 0) }, in: CGRect(origin: .zero, size: geo.size))
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { navigationState.selectedItemIDs.removeAll() }
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        let rect = rects[index]
                        if rect.width >= 1, rect.height >= 1 {
                            tile(item, bytes: bytes[index] ?? 0, size: rect.size)
                                .frame(width: rect.width, height: rect.height)
                                .offset(x: rect.minX, y: rect.minY)
                        }
                    }
                }
                .animation(.easeOut(duration: 0.25), value: bytes)
            }
            .padding([.horizontal, .bottom], 8)
        }
        // Each visit measures again (showing the last sizes meanwhile), so a folder emptied since shows its new size.
        .task(id: navigationState.currentURL) {
            withdrawRequests()
            measureFolders(refresh: true)
        }
        .onChange(of: items.count) { measureFolders(refresh: false) }
        .onDisappear { withdrawRequests() }
    }

    private func tile(_ item: FileItem, bytes: Int64, size: CGSize) -> some View {
        let isSelected = navigationState.selectedItemIDs.contains(item.id)
        let label = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        return RoundedRectangle(cornerRadius: 3)
            .fill(Self.color(for: item).gradient)
            .overlay {
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(isSelected ? ThemeStore.shared.selection : Color.black.opacity(0.25), lineWidth: isSelected ? 2.5 : 0.5)
            }
            .overlay(alignment: .topLeading) {
                if size.width > 56, size.height > 30 {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                        Text(label).font(.system(size: 10)).opacity(0.85)
                    }
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 1, y: 0.5)
                    .padding(5)
                }
            }
            .padding(1)
            .contentShape(Rectangle())
            .help("\(item.name) — \(label)")
            .fileDragSource(item: item, navigationState: navigationState)
            .fileDropDestination { droppedURLs, _ in
                guard item.isNavigableDirectory else { return false }
                return navigationState.acceptDrop(droppedURLs, into: item.url)
            } isTargeted: { targeted in
                guard item.isNavigableDirectory else { return }
                SpringLoader.shared.target(targeted, id: item.url) { navigationState.navigateTo(item.url) }
            }
            .opacity(navigationState.isCut(item) ? 0.45 : 1)
            .onTapGesture {
                if clicks.isDoubleClick(on: item.url) { onActivate(item); return }
                navigationState.click(item, command: NSEvent.clickModifiers.contains(.command), shift: NSEvent.clickModifiers.contains(.shift))
            }
            .onRightClickSelect {
                if !navigationState.selectedItemIDs.contains(item.id) { navigationState.selectedItemIDs = [item.id] }
            }
            .onMiddleClick {
                if item.isNavigableDirectory { workspace?.open(item.url, from: navigationState, newTab: true) }
            }
            .contextMenu { contextMenuBuilder(item) }
            .fileItemAccessibility(item, isSelected: isSelected) { onActivate(item) }
            .accessibilityValue(label)
    }

    /// A file's own size, a folder's measured size, or nil while it is unmeasured.
    private func size(of item: FileItem) -> Int64? {
        item.isDirectory ? sizes.size(for: item.url) : item.fileSize
    }

    /// Asks for every local folder (with `refresh`) or only the unmeasured ones; server folders have no size to measure.
    private func measureFolders(refresh: Bool) {
        for item in navigationState.filteredAndSortedItems where item.isDirectory && !item.isRemote {
            let url = item.url.standardizedFileURL
            guard !requested.contains(url), refresh || sizes.size(for: url) == nil else { continue }
            requested.insert(url)
            sizes.requestSize(for: url)
        }
    }

    /// Leaving the folder or the view stops scans nothing else is waiting for.
    private func withdrawRequests() {
        for url in requested { sizes.cancel(url) }
        requested.removeAll()
    }

    static func color(for item: FileItem) -> Color {
        if item.isDirectory && !item.isPackage { return .blue }
        guard let type = UTType(filenameExtension: item.url.pathExtension) else { return .gray }
        if item.isPackage || type.conforms(to: .application) { return .indigo }
        if type.conforms(to: .image) { return .purple }
        if type.conforms(to: .movie) { return .pink }
        if type.conforms(to: .audio) { return .orange }
        if type.conforms(to: .archive) || type.conforms(to: .diskImage) { return .brown }
        if type.conforms(to: .sourceCode) || type.conforms(to: .script) { return .green }
        if type.conforms(to: .pdf) || type.conforms(to: .text) || type.conforms(to: .presentation) || type.conforms(to: .spreadsheet) { return .teal }
        return .gray
    }
}
