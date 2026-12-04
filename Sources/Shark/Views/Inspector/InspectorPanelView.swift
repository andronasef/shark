import SwiftUI
import AppKit

public struct InspectorPanelView: View {
    let targetURL: URL
    @Binding var isPresented: Bool
    var navigationState: NavigationState?

    @State private var metadata: FileMetadata?
    /// The listed row for a server target, drawn with its type icon.
    @State private var remoteItem: FileItem?
    @State private var thumbnail: NSImage?
    @State private var sha256: String?
    @State private var isCalculatingHash = false
    @State private var hashTask: Task<Void, Never>?
    @State private var hashID = UUID()

    public init(targetURL: URL, isPresented: Binding<Bool>, navigationState: NavigationState? = nil) {
        self.targetURL = targetURL
        self.navigationState = navigationState
        self._isPresented = isPresented
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            headerBar

            Divider()

            ScrollView {
                VStack(spacing: 16) {
                    // Preview & Title
                    previewSection

                    Divider()

                    if let meta = metadata {
                        if !isRemote {
                            GetInfoExtras(urls: infoURLs, navigationState: navigationState)

                            Divider()
                        }

                        if infoURLs.count > 1 && !isRemote {
                            // The details below belong to one file; with several selected only the shared Tags apply.
                            tagsRow
                        } else {
                            // General Attributes
                            generalSection(meta)

                            Divider()

                            // POSIX Permissions
                            permissionsSection(meta)

                            // Media Section (if applicable)
                            if let dimensions = meta.imageDimensions {
                                Divider()
                                mediaSection(dimensions)
                            }

                            if !meta.isDirectory && !isRemote {
                                Divider()
                                checksumSection
                            }
                        }
                    } else {
                        ProgressView()
                            .padding(.top, 40)
                    }
                }
                .padding(16)
            }
        }
        .frame(width: 280)
        .background(Color(nsColor: .windowBackgroundColor))
        .task(id: targetURL) {
            await loadMetadata()
        }
        .onDisappear { cancelHash() }
    }

    /// A server item: read-only details from the listing, with no tags, Open with, Locked or checksum.
    private var isRemote: Bool { targetURL.scheme == "sftp" }

    /// The whole selection when several items are selected, otherwise the one shown.
    private var infoURLs: [URL] {
        guard let nav = navigationState, nav.selectedItems.count > 1 else { return [targetURL] }
        return nav.selectedItems.map(\.url)
    }

    private var headerBar: some View {
        HStack {
            Label(L10n.text("Information"), systemImage: "info.circle")
                .font(.system(size: 12, weight: .semibold))

            Spacer()

            Button(action: {
                isPresented = false
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help(L10n.text("Close Inspector (F11)"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var previewSection: some View {
        VStack(spacing: 8) {
            if let remoteItem {
                FileItemIconView(item: remoteItem, size: 64)
                    .frame(width: 96, height: 96)
            } else if let thumb = thumbnail {
                Image(nsImage: thumb)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 96, height: 96)
                    .cornerRadius(6)
                    .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
            } else {
                Image(systemName: metadata?.isDirectory == true ? "folder.fill" : "doc.fill")
                    .font(.system(size: 64))
                    .foregroundColor(metadata?.isDirectory == true ? .accentColor : .secondary)
                    .frame(width: 96, height: 96)
            }

            Text(metadata?.name ?? targetURL.lastPathComponent)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(2)
                .multilineTextAlignment(.center)

            Text(metadata?.kindDescription ?? "")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func generalSection(_ meta: FileMetadata) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("General")

            metadataRow(L10n.text("Size"), meta.isDirectory ? "--" : L10n.format("%@ (%@ bytes)", meta.formattedSize, meta.fileSize.formatted(.number.locale(AppLocalization.locale))))

            HStack(alignment: .top) {
                Text(L10n.text("Where"))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .frame(width: 65, alignment: .leading)

                Text(meta.url.deletingLastPathComponent().path)
                    .font(.system(size: 11))
                    .lineLimit(2)
                    .truncationMode(.middle)

                Spacer()

                Button(action: {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(meta.url.path, forType: .string)
                }) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help(L10n.text("Copy Path"))
            }

            if !isRemote { tagsRow }

            if let mod = meta.dateModified {
                metadataRow(L10n.text("Modified"), mod.formatted(date: .abbreviated, time: .shortened))
            }
            // A server listing carries neither; they are nil there.
            if let crt = meta.dateCreated {
                metadataRow(L10n.text("Created"), crt.formatted(date: .abbreviated, time: .shortened))
            }
            if let acc = meta.dateAccessed {
                metadataRow(L10n.text("Accessed"), acc.formatted(date: .abbreviated, time: .shortened))
            }
        }
    }

    private func permissionsSection(_ meta: FileMetadata) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("POSIX Permissions")

            metadataRow(L10n.text("Mode"), "\(meta.octalPermissions) (\(meta.symbolicPermissions))")
            metadataRow(L10n.text("Owner"), meta.ownerName)
            metadataRow(L10n.text("Group"), meta.groupName)
        }
    }

    private func mediaSection(_ dimensions: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Media Details")

            metadataRow(L10n.text("Dimensions"), "\(Int(dimensions.width)) × \(Int(dimensions.height)) px")
        }
    }

    private var checksumSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Checksum")

            if let hash = sha256 {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("SHA-256")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button(action: {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(hash, forType: .string)
                        }) {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(L10n.text("Copy SHA-256"))
                    }
                    Text(hash)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.primary)
                        .textSelection(.enabled)
                }
            } else if isCalculatingHash {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.7)
                    Text(L10n.text("Calculating SHA-256..."))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            } else {
                Button(L10n.text("Calculate SHA-256")) {
                    calculateHash()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    /// Tags of the whole selection (the target when nothing is selected), edited in one step.
    @ViewBuilder private var tagsRow: some View {
        if let nav = navigationState {
            let selected = nav.selectedItems
            let targets = selected.isEmpty ? nav.items.filter { $0.url == targetURL } : selected
            if !targets.isEmpty {
                let shared = targets[0].tags.filter { tag in targets.allSatisfy { $0.tags.contains(tag) } }
                HStack(alignment: .center) {
                    Text(L10n.text("Tags"))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .frame(width: 65, alignment: .leading)
                    if shared.isEmpty {
                        Text("--").font(.system(size: 11)).foregroundColor(.secondary)
                    } else {
                        TagDots(tags: shared)
                    }
                    Spacer()
                    Button { Task { await nav.editTags(targets) } } label: {
                        Image(systemName: "tag").font(.system(size: 10)).foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(L10n.text("Tags…"))
                    .accessibilityLabel(L10n.text("Tags…"))
                }
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(L10n.text(title))
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.secondary)
    }

    private func metadataRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(L10n.text(label))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .frame(width: 65, alignment: .leading)
            Text(value)
                .font(.system(size: 11))
                .foregroundColor(.primary)
            Spacer()
        }
    }

    private func loadMetadata() async {
        cancelHash()
        sha256 = nil
        metadata = nil
        thumbnail = nil
        remoteItem = nil
        let url = targetURL
        if isRemote {
            // Straight from the listing: nothing is read from the server and nothing downloaded.
            let item = remoteListedItem(for: url)
            remoteItem = item
            metadata = FileMetadata(remote: item)
            return
        }
        let meta = await MetadataExtractor.shared.extractMetadata(for: url)
        guard !Task.isCancelled else { return }
        metadata = meta
        let thumb = await ThumbnailService.shared.thumbnail(for: url, size: CGSize(width: 192, height: 192))
        guard !Task.isCancelled else { return }
        thumbnail = thumb
    }

    /// The row the pane listed for `url`; the folder the pane is on is not in its own listing, so it is described as a folder.
    private func remoteListedItem(for url: URL) -> FileItem {
        if let listed = navigationState?.items.first(where: { $0.url == url }) { return listed }
        let name = url.lastPathComponent.isEmpty ? (url.host ?? "") : url.lastPathComponent
        return FileItem(url: url, name: name, isDirectory: true)
    }

    private func cancelHash() {
        hashTask?.cancel()
        hashTask = nil
        hashID = UUID()
        isCalculatingHash = false
    }

    private func calculateHash() {
        cancelHash()
        let id = hashID
        let url = targetURL
        isCalculatingHash = true
        hashTask = Task {
            let hash = await MetadataExtractor.shared.computeSHA256(for: url)
            guard !Task.isCancelled, hashID == id else { return }
            sha256 = hash
            isCalculatingHash = false
            hashTask = nil
        }
    }
}

/// Shown for Recents, a tag or a Smart Folder while nothing is selected: they are not folders to describe.
struct InspectorPlaceholderView: View {
    let title: String
    @Binding var isPresented: Bool

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Label(L10n.text("Information"), systemImage: "info.circle")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Button { isPresented = false } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help(L10n.text("Close Inspector (F11)"))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(nsColor: .controlBackgroundColor))
            Divider()
            Text(title).font(.system(size: 13, weight: .semibold)).padding(.top, 24)
            Text(L10n.text("Select an item to see its information."))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            Spacer()
        }
        .frame(width: 280)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
