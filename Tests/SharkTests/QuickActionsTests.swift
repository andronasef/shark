import XCTest
import ImageIO
import PDFKit
import UniformTypeIdentifiers
@testable import Shark

final class QuickActionsTests: XCTestCase {
    private var dir: URL!
    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("quick-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private func makePNG(_ name: String, width: Int, height: Int) throws -> URL {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let url = dir.appendingPathComponent(name)
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return url
    }

    private func size(_ url: URL) -> (Int, Int)? {
        guard let s = CGImageSourceCreateWithURL(url as CFURL, nil), let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any] else { return nil }
        return (p[kCGImagePropertyPixelWidth] as! Int, p[kCGImagePropertyPixelHeight] as! Int)
    }

    func testRotateSwapsSidesKeepsOriginalAndNamesSafely() throws {
        let image = try makePNG("a.png", width: 40, height: 20)
        let first = try QuickActions.rotate([image], clockwise: true)
        let second = try QuickActions.rotate([image], clockwise: false)
        XCTAssertEqual(first[0].lastPathComponent, "a rotated.png")
        XCTAssertEqual(second[0].lastPathComponent, "a rotated 2.png")
        XCTAssertEqual(size(first[0])?.0, 20); XCTAssertEqual(size(first[0])?.1, 40)
        XCTAssertEqual(size(image)?.0, 40)
    }

    func testConvertWritesNewFormatAndNeverOverwrites() throws {
        let image = try makePNG("pic.png", width: 8, height: 8)
        let jpg = try QuickActions.convert([image], to: .jpeg)
        XCTAssertTrue(["pic.jpeg", "pic.jpg"].contains(jpg[0].lastPathComponent))
        let again = try QuickActions.convert([image], to: .jpeg)
        XCTAssertNotEqual(again[0], jpg[0])
        XCTAssertTrue(FileManager.default.fileExists(atPath: image.path))
    }

    func testPDFKeepsSelectionOrderAndRefusesNonImages() throws {
        let a = try makePNG("a.png", width: 10, height: 10), b = try makePNG("b.png", width: 30, height: 10)
        let pdf = try QuickActions.createPDF(from: [b, a])
        XCTAssertEqual(pdf.lastPathComponent, "b.pdf")
        let doc = PDFDocument(url: pdf)!
        XCTAssertEqual(doc.pageCount, 2)
        XCTAssertGreaterThan(doc.page(at: 0)!.bounds(for: .mediaBox).width, doc.page(at: 1)!.bounds(for: .mediaBox).width)
        let text = dir.appendingPathComponent("t.txt"); try "x".write(to: text, atomically: true, encoding: .utf8)
        XCTAssertFalse(QuickActions.canMakePDF([a, text]))
        XCTAssertTrue(QuickActions.canMakePDF([a, pdf]))
        XCTAssertFalse(QuickActions.canMakeImages([pdf]))
    }

    func testLockedPDFIsRefusedInsteadOfDroppingItsPages() throws {
        let plain = PDFDocument()
        plain.insert(PDFPage(image: NSImage(size: NSSize(width: 10, height: 10), flipped: false) { _ in true })!, at: 0)
        let locked = dir.appendingPathComponent("locked.pdf")
        XCTAssertTrue(plain.write(to: locked, withOptions: [.userPasswordOption: "pw", .ownerPasswordOption: "pw"]))
        XCTAssertEqual(PDFDocument(url: locked)?.isLocked, true)
        XCTAssertThrowsError(try QuickActions.createPDF(from: [locked]))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".pdf") }, ["locked.pdf"], "no PDF was written")
    }

    func testUnreadableImageFailsWithoutLeavingOutput() throws {
        let bad = dir.appendingPathComponent("bad.png"); try "nope".write(to: bad, atomically: true, encoding: .utf8)
        let good = try makePNG("g.png", width: 4, height: 4)
        XCTAssertThrowsError(try QuickActions.rotate([good, bad], clockwise: true))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("g rotated.png").path))
    }
}
