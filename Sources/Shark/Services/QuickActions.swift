import AppKit
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// Image and PDF actions from the context menu. Every action writes new files beside the originals
/// and never touches them; names that are taken get " 2", " 3", …
enum QuickActions {
    enum Failure: LocalizedError {
        case unreadable(String), cannotWrite(String)
        var errorDescription: String? {
            switch self {
            case .unreadable(let name): return L10n.format("“%@” could not be read as an image.", name)
            case .cannotWrite(let name): return L10n.format("“%@” could not be written.", name)
            }
        }
    }

    /// Decided from the type alone: opening the file here would decode it for every menu build and
    /// download a cloud-only file. An image that cannot be read fails with `Failure.unreadable` when used.
    static func isImage(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType)?.conforms(to: .image) == true
    }

    static func isPDF(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType)?.conforms(to: .pdf) == true
    }

    static func canMakeImages(_ urls: [URL]) -> Bool { !urls.isEmpty && urls.allSatisfy(isImage) }
    static func canMakePDF(_ urls: [URL]) -> Bool { !urls.isEmpty && urls.allSatisfy { isImage($0) || isPDF($0) } }

    /// "name suffix.ext", then "name suffix 2.ext" … until unused.
    static func freeURL(in directory: URL, base: String, suffix: String, ext: String) -> URL {
        var n = 1
        while true {
            let name = base + suffix + (n == 1 ? "" : " \(n)")
            let url = directory.appendingPathComponent(ext.isEmpty ? name : "\(name).\(ext)")
            if !FileManager.default.fileExists(atPath: url.path) { return url }
            n += 1
        }
    }

    /// The image with its EXIF orientation applied, so rotating works on what the user sees.
    private static func upright(_ url: URL) throws -> (CGImage, CFDictionary?, CFString?) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw Failure.unreadable(url.lastPathComponent) }
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let longest = max(props?[kCGImagePropertyPixelWidth] as? Int ?? 0, props?[kCGImagePropertyPixelHeight] as? Int ?? 0)
        guard longest > 0 else { throw Failure.unreadable(url.lastPathComponent) }   // no size, so a thumbnail would be 1x1
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: longest]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw Failure.unreadable(url.lastPathComponent) }
        var keep = props ?? [:]
        keep[kCGImagePropertyOrientation] = nil
        keep[kCGImagePropertyTIFFDictionary] = (keep[kCGImagePropertyTIFFDictionary] as? [CFString: Any]).map { var t = $0; t[kCGImagePropertyTIFFOrientation] = nil; return t }
        return (image, keep as CFDictionary, CGImageSourceGetType(source))
    }

    private static func rotated(_ image: CGImage, clockwise: Bool) -> CGImage? {
        let w = image.width, h = image.height
        guard let ctx = CGContext(data: nil, width: h, height: w, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: image.colorSpace?.model == .rgb ? image.colorSpace! : CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.translateBy(x: CGFloat(h) / 2, y: CGFloat(w) / 2)
        ctx.rotate(by: clockwise ? -.pi / 2 : .pi / 2)
        ctx.draw(image, in: CGRect(x: -CGFloat(w) / 2, y: -CGFloat(h) / 2, width: CGFloat(w), height: CGFloat(h)))
        return ctx.makeImage()
    }

    private static func write(_ image: CGImage, properties: CFDictionary?, as type: UTType, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else { throw Failure.cannotWrite(url.lastPathComponent) }
        CGImageDestinationAddImage(destination, image, properties)
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: url)
            throw Failure.cannotWrite(url.lastPathComponent)
        }
    }

    /// Writes "name rotated.ext" for each image. A failure removes what this call already wrote.
    static func rotate(_ urls: [URL], clockwise: Bool) throws -> [URL] {
        try produce(urls) { url in
            let (image, props, type) = try upright(url)
            let format = type.flatMap { UTType($0 as String) } ?? .png
            // A format ImageIO cannot write (GIF animations aside) falls back to PNG.
            let canWrite = (CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []).contains(format.identifier)
            let out = canWrite ? format : .png
            let target = freeURL(in: url.deletingLastPathComponent(), base: url.deletingPathExtension().lastPathComponent, suffix: " rotated", ext: out.preferredFilenameExtension ?? url.pathExtension)
            guard let turned = rotated(image, clockwise: clockwise) else { throw Failure.cannotWrite(url.lastPathComponent) }
            try write(turned, properties: props, as: out, to: target)
            return target
        }
    }

    /// Writes "name.ext" in the new format beside each image (" 2" when that name is taken).
    static func convert(_ urls: [URL], to type: UTType) throws -> [URL] {
        try produce(urls) { url in
            let (image, props, _) = try upright(url)
            let target = freeURL(in: url.deletingLastPathComponent(), base: url.deletingPathExtension().lastPathComponent, suffix: "", ext: type.preferredFilenameExtension ?? "")
            try write(image, properties: props, as: type, to: target)
            return target
        }
    }

    /// One PDF from the images and PDFs, in the order given, named after the first and saved beside it.
    static func createPDF(from urls: [URL]) throws -> URL {
        let document = PDFDocument()
        for url in urls {
            if isPDF(url) {
                // A locked document reports no pages; copying it would silently produce a shorter PDF.
                guard let source = PDFDocument(url: url), !source.isLocked, source.pageCount > 0 else { throw Failure.unreadable(url.lastPathComponent) }
                for index in 0..<source.pageCount { if let page = source.page(at: index) { document.insert(page, at: document.pageCount) } }
            } else {
                guard let image = try? upright(url).0 else { throw Failure.unreadable(url.lastPathComponent) }
                let size = NSSize(width: image.width, height: image.height)
                guard let page = PDFPage(image: NSImage(cgImage: image, size: size)) else { throw Failure.unreadable(url.lastPathComponent) }
                document.insert(page, at: document.pageCount)
            }
        }
        guard let first = urls.first else { throw Failure.cannotWrite("PDF") }
        let target = freeURL(in: first.deletingLastPathComponent(), base: first.deletingPathExtension().lastPathComponent, suffix: "", ext: "pdf")
        guard document.write(to: target) else { throw Failure.cannotWrite(target.lastPathComponent) }
        return target
    }

    /// Markup is Preview's: hand the files over; the user picks Markup in Preview's toolbar.
    static func previewURL() -> URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Preview") }

    private static func produce(_ urls: [URL], _ make: (URL) throws -> URL) throws -> [URL] {
        var created: [URL] = []
        do { for url in urls { created.append(try make(url)) } }
        catch { for url in created { try? FileManager.default.removeItem(at: url) }; throw error }
        return created
    }
}
