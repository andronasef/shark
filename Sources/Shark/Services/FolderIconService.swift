import AppKit
import SwiftUI

@MainActor
public final class FolderIconService {
    public static let shared = FolderIconService()

    public enum FolderColor: String, CaseIterable, Identifiable {
        case blue = "blue"
        case purple = "purple"
        case green = "green"
        case orange = "orange"
        case red = "red"
        case yellow = "yellow"
        case lime = "lime"
        case gray = "gray"
        case black = "black"

        public var id: String { rawValue }

        public var displayName: String {
            rawValue.capitalized
        }

        /// The bundled color closest in hue to `color`; a colorless one gives gray, or black when very dark.
        static func nearest(to color: NSColor) -> FolderColor {
            guard let rgb = color.usingColorSpace(.sRGB) else { return .blue }
            guard rgb.saturationComponent > 0.15, rgb.brightnessComponent > 0.1 else {
                return rgb.brightnessComponent < 0.25 ? .black : .gray
            }
            let hue = rgb.hueComponent * 360
            let hues: [(FolderColor, CGFloat)] = [(.red, 0), (.orange, 30), (.yellow, 50), (.lime, 85), (.green, 130), (.blue, 210), (.purple, 285)]
            func distance(_ other: CGFloat) -> CGFloat { min(abs(hue - other), 360 - abs(hue - other)) }
            return hues.min { distance($0.1) < distance($1.1) }!.0
        }
    }

    /// Misses are cached too (as nil): without that, every folder cell drawn re-checked up to
    /// four paths on disk on the main thread when an icon is not shipped.
    private var cachedIcons: [String: NSImage?] = [:]

    private init() {}

    /// Locates the Assets/Icons folder either inside Bundle.main.resourceURL or next to project root
    private func iconURL(for color: FolderColor) -> URL? {
        let filename = "macos-folder-\(color.rawValue)512x512@2x.svg"

        // 1. Check inside App Bundle Resources
        if let resourceURL = Bundle.main.resourceURL {
            let inBundle = resourceURL.appendingPathComponent("Icons").appendingPathComponent(filename)
            if FileManager.default.fileExists(atPath: inBundle.path) {
                return inBundle
            }
            let directInBundle = resourceURL.appendingPathComponent(filename)
            if FileManager.default.fileExists(atPath: directInBundle.path) {
                return directInBundle
            }
        }

        // 2. Fallback to developer workspace Assets/Icons
        let devPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Assets/Icons")
            .appendingPathComponent(filename)
        if FileManager.default.fileExists(atPath: devPath.path) {
            return devPath
        }

        // 3. Absolute known path
        let fixedPath = URL(fileURLWithPath: "/Users/andrew/Documents/Work/Dev/Projects/Personalss/shark/Assets/Icons/\(filename)")
        if FileManager.default.fileExists(atPath: fixedPath.path) {
            return fixedPath
        }

        return nil
    }

    public func folderIcon(color: FolderColor = .blue) -> NSImage? {
        let key = color.rawValue
        if let cached = cachedIcons[key] { return cached }
        let image = iconURL(for: color).flatMap(NSImage.init(contentsOf:))
        cachedIcons[key] = .some(image)  // a plain nil would remove the key instead of caching the miss
        return image
    }

    // MARK: - Custom folder icons

    /// A hidden image inside a folder that Shark shows as the folder's icon. Finder ignores it.
    nonisolated public static let hiddenIconName = ".folder-icon.png"

    /// What goes on the front of a customized folder.
    public enum Badge: Equatable {
        case none
        case symbol(String)
        case emoji(String)
    }

    /// A Shark folder in `color` with `badge` stamped on its front, 512 pt (1024 px at 2x) like the shipped SVGs.
    public func composedIcon(color: FolderColor, badge: Badge) -> NSImage? {
        guard let folder = folderIcon(color: color) else { return nil }
        let side: CGFloat = 512
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            folder.draw(in: rect)
            // The folder's front panel sits a little below the middle of the square.
            let center = CGPoint(x: rect.midX, y: rect.height * 0.43)
            switch badge {
            case .none:
                break
            case .symbol(let name):
                // A dark stamp reads on every color; the dark folders get a light one.
                let tint: NSColor = [.black, .gray].contains(color) ? .white.withAlphaComponent(0.75) : .black.withAlphaComponent(0.3)
                let config = NSImage.SymbolConfiguration(pointSize: side * 0.26, weight: .semibold)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [tint]))
                guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else { break }
                let fit = min(1, side * 0.42 / max(symbol.size.width, symbol.size.height))
                let size = NSSize(width: symbol.size.width * fit, height: symbol.size.height * fit)
                symbol.draw(in: NSRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height))
            case .emoji(let text):
                let string = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: side * 0.3)])
                let size = string.size()
                string.draw(at: NSPoint(x: center.x - size.width / 2, y: center.y - size.height / 2))
            }
            return true
        }
        return image
    }

    /// Sets (or, with nil, removes) the custom icon of each folder, the same way Finder's Get Info does,
    /// so Finder and other apps show it too. Returns the folders that refused.
    @discardableResult
    public func setCustomIcon(_ icon: NSImage?, on folders: [URL]) -> [URL] {
        folders.filter { !NSWorkspace.shared.setIcon(icon, forFile: $0.path, options: []) }
    }

    /// Writes `icon` as `.folder-icon.png` (1024 px, aspect-fit) inside each folder. Returns the folders that refused.
    @discardableResult
    public func setHiddenIcon(_ icon: NSImage, on folders: [URL]) -> [URL] {
        let side = 1024
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return folders }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let fit = min(CGFloat(side) / max(icon.size.width, 1), CGFloat(side) / max(icon.size.height, 1))
        let size = NSSize(width: icon.size.width * fit, height: icon.size.height * fit)
        icon.draw(in: NSRect(x: (CGFloat(side) - size.width) / 2, y: (CGFloat(side) - size.height) / 2, width: size.width, height: size.height))
        NSGraphicsContext.restoreGraphicsState()
        guard let png = rep.representation(using: .png, properties: [:]) else { return folders }
        return folders.filter { (try? png.write(to: $0.appendingPathComponent(Self.hiddenIconName), options: .atomic)) == nil }
    }

    /// Removes both kinds of custom icon. Returns the folders that refused.
    @discardableResult
    public func resetIcon(on folders: [URL]) -> [URL] {
        let failed = Set(setCustomIcon(nil, on: folders)).union(trashHiddenIcon(on: folders))
        return folders.filter(failed.contains)
    }

    /// Moves `.folder-icon.png` to the Trash, since someone may have put it there by hand. Returns the folders that refused.
    @discardableResult
    public func trashHiddenIcon(on folders: [URL]) -> [URL] {
        folders.filter { folder in
            let hidden = folder.appendingPathComponent(Self.hiddenIconName)
            guard FileManager.default.fileExists(atPath: hidden.path) else { return false }
            return (try? FileManager.default.trashItem(at: hidden, resultingItemURL: nil)) == nil
        }
    }

    /// A folder's `.folder-icon.png`, read as a 512 px thumbnail: it comes from any folder Shark browses, so a huge
    /// image must not be decoded whole, and a link of that name is not followed.
    nonisolated static func loadHiddenIcon(_ url: URL) -> NSImage? {
        guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 512,
                  kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }
}
