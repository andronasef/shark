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
            if item.isDirectory && !item.isPackage {
                if let customFolder = FolderIconService.shared.folderIcon(color: .blue) {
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
            } else if item.isPackage {
                // Apps and other bundles carry their own icon, as in Finder.
                PackageIconView(item: item, size: size)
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
                Image(systemName: "shippingbox")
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
/// The key holds the modification date, so a bundle replaced at the same path misses the cache.
@MainActor
enum PackageIconCache {
    private static let cache = NSCache<NSString, NSImage>()

    static func key(for item: FileItem) -> String {
        "\(item.url.path)|\(item.dateModified.timeIntervalSinceReferenceDate)"
    }

    static func cached(for item: FileItem) -> NSImage? {
        cache.object(forKey: key(for: item) as NSString)
    }

    static func load(for item: FileItem) async -> NSImage {
        if let cached = cached(for: item) { return cached }
        let path = item.url.path
        let icon = await Task.detached(priority: .utility) { NSWorkspace.shared.icon(forFile: path) }.value
        cache.setObject(icon, forKey: key(for: item) as NSString)
        return icon
    }
}
