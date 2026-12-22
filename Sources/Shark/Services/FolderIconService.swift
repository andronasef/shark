import AppKit
import CoreImage
import SwiftUI
import UniformTypeIdentifiers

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
        /// `font` is a family name; nil is the system font.
        case text(String, font: String?)
        case image(NSImage)
    }

    /// How a badge sits on the folder. The defaults are Shark's own look.
    struct BadgeStyle: Equatable {
        /// For symbols and text; nil stamps a dark or light mark that suits the folder.
        var color: NSColor?
        var scale: CGFloat = 1
        var opacity: CGFloat = 1
        /// Moved right and up from the middle of the folder's front, as a fraction of the icon's side.
        var x: CGFloat = 0
        var y: CGFloat = 0
    }

    /// A Shark folder in `color`, or in any color with `tint`, with `badge` stamped on its front,
    /// 512 pt (1024 px at 2x) like the shipped SVGs.
    func composedIcon(color: FolderColor, tint: NSColor? = nil, badge: Badge, style: BadgeStyle = BadgeStyle()) -> NSImage? {
        guard let folder = tint.map(tintedFolder) ?? folderIcon(color: color) else { return nil }
        let side: CGFloat = 512
        let lightMark = tint.map { Self.luminance($0) < 0.5 } ?? [.black, .gray].contains(color)
        // A dark stamp reads on every color; the dark folders get a light one.
        let mark = style.color ?? (lightMark ? .white.withAlphaComponent(0.75) : .black.withAlphaComponent(0.3))
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            folder.draw(in: rect)
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            // The folder's front panel sits a little below the middle of the square.
            let center = CGPoint(x: rect.midX + style.x * side, y: rect.height * 0.43 + style.y * side)
            /// Where a badge of `size` goes, shrunk to fit `limit` (both before the user's own scale).
            func frame(_ size: NSSize, within limit: NSSize) -> NSRect {
                let fit = min(1, limit.width / max(size.width, 1), limit.height / max(size.height, 1)) * style.scale
                let size = NSSize(width: size.width * fit, height: size.height * fit)
                return NSRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
            }
            func draw(_ string: NSAttributedString, within limit: NSSize) {
                let size = string.size()
                let target = frame(size, within: limit)
                context.translateBy(x: target.minX, y: target.minY)
                context.scaleBy(x: target.width / max(size.width, 1), y: target.height / max(size.height, 1))
                string.draw(at: .zero)
            }
            context.saveGState()
            defer { context.restoreGState() }
            context.setAlpha(style.opacity)
            switch badge {
            case .none:
                break
            case .symbol(let name):
                let config = NSImage.SymbolConfiguration(pointSize: side * 0.26, weight: .semibold)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [mark]))
                guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else { break }
                symbol.draw(in: frame(symbol.size, within: NSSize(width: side * 0.42, height: side * 0.42)))
            case .emoji(let text):
                draw(NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: side * 0.3)]),
                     within: NSSize(width: side, height: side))
            case .text(let text, let family):
                let size = side * 0.3
                let font = family.flatMap { NSFontManager.shared.font(withFamily: $0, traits: .boldFontMask, weight: 9, size: size)
                    ?? NSFontManager.shared.font(withFamily: $0, traits: [], weight: 5, size: size) }
                    ?? .systemFont(ofSize: size, weight: .bold)
                // Drawn solid in one layer, so letters that touch (Arabic, script fonts) show no darker seams.
                context.setAlpha(style.opacity * mark.alphaComponent)
                context.beginTransparencyLayer(auxiliaryInfo: nil)
                draw(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: mark.withAlphaComponent(1)]),
                     within: NSSize(width: side * 0.72, height: side * 0.45))
                context.endTransparencyLayer()
            case .image(let image):
                // An image is any size: bring it to the badge's box, up or down.
                let box = side * 0.46
                let fill = box / max(image.size.width, image.size.height, 1)
                image.draw(in: frame(NSSize(width: image.size.width * fill, height: image.size.height * fill), within: NSSize(width: box, height: box)))
            }
            return true
        }
    }

    private static func luminance(_ color: NSColor) -> CGFloat {
        guard let rgb = color.usingColorSpace(.sRGB) else { return 1 }
        return 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent
    }

    private var lastTinted: (color: NSColor, image: NSImage)?
    private let tintContext = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])

    /// The gray folder moved to `color`, keeping its shading: its front, 70% gray, becomes exactly `color`.
    private func tintedFolder(_ color: NSColor) -> NSImage? {
        if let lastTinted, lastTinted.color == color { return lastTinted.image }
        guard let rgb = color.usingColorSpace(.sRGB),
              let gray = folderIcon(color: .gray).flatMap({ Self.bitmap($0, side: 1024) })?.cgImage else { return nil }
        let front: CGFloat = 0.7
        let moved = CIImage(cgImage: gray).applyingFilter("CIColorMatrix", parameters: [
            "inputBiasVector": CIVector(x: rgb.redComponent - front, y: rgb.greenComponent - front, z: rgb.blueComponent - front, w: 0),
        ]).applyingFilter("CIColorClamp")
        guard let result = tintContext.createCGImage(moved, from: moved.extent) else { return nil }
        let image = NSImage(cgImage: result, size: NSSize(width: 512, height: 512))
        lastTinted = (color, image)
        return image
    }

    /// `icon` drawn aspect-fit into a square of `side` pixels.
    static func bitmap(_ icon: NSImage, side: Int) -> NSBitmapImageRep? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0)?.retagging(with: .sRGB) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        let fit = min(CGFloat(side) / max(icon.size.width, 1), CGFloat(side) / max(icon.size.height, 1))
        let size = NSSize(width: icon.size.width * fit, height: icon.size.height * fit)
        icon.draw(in: NSRect(x: (CGFloat(side) - size.width) / 2, y: (CGFloat(side) - size.height) / 2, width: size.width, height: size.height))
        return rep
    }

    /// `icon` as an `.icns` file in every size macOS uses, 16 to 1024 px.
    func icns(_ icon: NSImage) -> Data? {
        let sides = [16, 32, 128, 256, 512, 1024]
        let data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, UTType.icns.identifier as CFString, sides.count, nil) else { return nil }
        for side in sides {
            guard let image = Self.bitmap(icon, side: side)?.cgImage else { return nil }
            // The format has 1024 px only as 512 pt at 2x; without the resolution ImageIO drops it.
            let retina = [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144] as CFDictionary
            CGImageDestinationAddImage(file, image, side == 1024 ? retina : nil)
        }
        return CGImageDestinationFinalize(file) ? data as Data : nil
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
        guard let png = Self.bitmap(icon, side: 1024)?.representation(using: .png, properties: [:]) else { return folders }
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
