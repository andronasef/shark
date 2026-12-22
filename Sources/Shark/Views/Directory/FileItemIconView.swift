import SwiftUI
import AppKit

public struct FileItemIconView: View {
    public let item: FileItem
    public let size: CGFloat

    public init(item: FileItem, size: CGFloat = 18) {
        self.item = item
        self.size = size
    }

    public var body: some View {
        Group {
            if item.isDirectory && !item.isPackage && item.customIconDate == nil {
                if let customFolder = FolderIconService.shared.folderIcon(color: ThemeStore.shared.folderColor) {
                    Image(nsImage: customFolder)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: size, height: size)
                } else {
                    Image(systemName: "folder.fill")
                        .font(.system(size: size * 0.8))
                        .foregroundColor(.accentColor)
                        .frame(width: size, height: size)
                }
            } else if item.isPackage || item.isAlias || item.customIconDate != nil {
                // Apps, bundles and folders with a custom icon carry their own; an alias shows its target's, with an arrow, as in Finder.
                PackageIconView(item: item, size: size)
                    .overlay(alignment: .bottomLeading) { if item.isAlias { AliasBadge(size: size) } }
            } else {
                Image(systemName: item.systemIconName)
                    .font(.system(size: size * 0.8))
                    .foregroundColor(.secondary)
                    .frame(width: size, height: size)
            }
        }
    }
}

/// A bundle's own icon. It is read off the main actor, so a long Applications folder does not hitch the
/// first time it scrolls into view; a plain box stands in until it arrives.
private struct PackageIconView: View {
    let item: FileItem
    let size: CGFloat
    @State private var icon: NSImage?

    var body: some View {
        Group {
            if let image = icon ?? PackageIconCache.cached(for: item) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: item.isDirectory && !item.isPackage ? "folder" : "shippingbox")
                    .font(.system(size: size * 0.8))
                    .foregroundColor(.secondary)
            }
        }
        .frame(width: size, height: size)
        .task(id: PackageIconCache.key(for: item)) {
            icon = await PackageIconCache.load(for: item)
        }
    }
}

/// NSWorkspace icons for bundles, cached so scrolling a long Applications folder stays cheap.
/// The key holds the modification and custom-icon dates, so a replaced bundle or a re-customized folder misses the cache.
@MainActor
enum PackageIconCache {
    private static let cache = NSCache<NSString, NSImage>()

    static func key(for item: FileItem) -> String {
        "\(item.url.path)|\(item.dateModified.timeIntervalSinceReferenceDate)|\(item.customIconDate?.timeIntervalSinceReferenceDate ?? 0)"
    }

    static func cached(for item: FileItem) -> NSImage? {
        cache.object(forKey: key(for: item) as NSString)
    }

    static func load(for item: FileItem) async -> NSImage {
        if let cached = cached(for: item) { return cached }
        // An alias shows what it points to; a broken one keeps its own (blank) icon.
        let path = item.isAlias ? ((try? URL(resolvingAliasFileAt: item.url, options: [.withoutUI, .withoutMounting]))?.path ?? item.url.path) : item.url.path
        let hidden = item.customIconDate == nil ? nil : item.url.appendingPathComponent(FolderIconService.hiddenIconName)
        let icon = await Task.detached(priority: .utility) {
            hidden.flatMap(FolderIconService.loadHiddenIcon) ?? NSWorkspace.shared.icon(forFile: path)
        }.value
        cache.setObject(icon, forKey: key(for: item) as NSString)
        return icon
    }
}

/// The small curved arrow Finder puts on an alias.
private struct AliasBadge: View {
    let size: CGFloat
    var body: some View {
        let side = max(8, size * 0.3)
        Image(systemName: "arrow.turn.up.right")
            .font(.system(size: side * 0.6, weight: .bold))
            .foregroundStyle(.black)
            .frame(width: side, height: side)
            .background(Circle().fill(.white))
            .shadow(color: .black.opacity(0.25), radius: 1)
            .accessibilityHidden(true)
    }
}
