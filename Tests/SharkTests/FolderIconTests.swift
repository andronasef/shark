import AppKit
import Foundation
import Testing
@testable import Shark

@MainActor
struct FolderIconTests {
    @Test func customIconIsDetectedChangedAndRemoved() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("shark-icon-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(FileSystemService.makeItem(folder).customIconDate == nil)

        let service = FolderIconService.shared
        let icon = try #require(service.composedIcon(color: .green, badge: .symbol("star.fill")))
        #expect(service.setCustomIcon(icon, on: [folder]).isEmpty)
        let first = try #require(FileSystemService.makeItem(folder).customIconDate)

        Thread.sleep(forTimeInterval: 0.05)
        #expect(service.setCustomIcon(service.composedIcon(color: .red, badge: .emoji("🚀")), on: [folder]).isEmpty)
        let second = try #require(FileSystemService.makeItem(folder).customIconDate)
        #expect(second != first, "a re-customized folder must compare unequal so it redraws")

        #expect(service.setCustomIcon(nil, on: [folder]).isEmpty)
        #expect(FileSystemService.makeItem(folder).customIconDate == nil)
    }

    @Test func everyColorAndListedSymbolComposes() {
        for color in FolderIconService.FolderColor.allCases {
            #expect(FolderIconService.shared.composedIcon(color: color, badge: .none) != nil, "\(color)")
        }
        for name in FolderIconSheet.symbols {
            #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, "\(name) is not an SF Symbol on this macOS")
        }
    }

    @Test func hiddenIconFileWinsAndResetTrashesIt() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("shark-hidden-icon-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let service = FolderIconService.shared
        let icon = try #require(service.composedIcon(color: .purple, badge: .emoji("🚀")))

        #expect(service.setHiddenIcon(icon, on: [folder]).isEmpty)
        let hidden = folder.appendingPathComponent(FolderIconService.hiddenIconName)
        let written = try #require(NSImage(contentsOf: hidden))
        #expect(written.representations.first?.pixelsWide == 1024)
        #expect(FileSystemService.makeItem(folder).customIconDate != nil)

        #expect(service.resetIcon(on: [folder]).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: hidden.path))
        #expect(FileSystemService.makeItem(folder).customIconDate == nil)
    }

    @Test func hiddenIconLoadsSmallAndIgnoresLinks() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("shark-hidden-load-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let icon = try #require(FolderIconService.shared.composedIcon(color: .blue, badge: .none))
        #expect(FolderIconService.shared.setHiddenIcon(icon, on: [folder]).isEmpty)
        let hidden = folder.appendingPathComponent(FolderIconService.hiddenIconName)
        let loaded = try #require(FolderIconService.loadHiddenIcon(hidden))
        #expect(max(loaded.size.width, loaded.size.height) <= 512)

        let linked = folder.appendingPathComponent("linked")
        try FileManager.default.createDirectory(at: linked, withIntermediateDirectories: true)
        let link = linked.appendingPathComponent(FolderIconService.hiddenIconName)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: hidden)
        #expect(FolderIconService.loadHiddenIcon(link) == nil)
    }

    /// The color at a point of `icon`, in percent from its top left.
    private func pixel(_ icon: NSImage?, _ x: Int, _ y: Int) throws -> NSColor {
        let icon = try #require(icon)
        let rep = try #require(FolderIconService.bitmap(icon, side: 200))
        var raw = [Int](repeating: 0, count: 4)
        rep.getPixel(&raw, atX: x * 2, y: y * 2)
        let parts = raw.map { CGFloat($0) / 255 }
        return NSColor(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: parts[3])
    }

    @Test func anyColorTintsTheFolderAndKeepsItsShape() throws {
        let service = FolderIconService.shared
        let teal = NSColor(srgbRed: 0.1, green: 0.6, blue: 0.55, alpha: 1)
        let icon = try #require(service.composedIcon(color: .blue, tint: teal, badge: .none))
        let front = try pixel(icon, 50, 60)
        #expect(abs(front.redComponent - 0.1) < 0.08 && abs(front.greenComponent - 0.6) < 0.08 && abs(front.blueComponent - 0.55) < 0.08, "got \(front)")
        #expect(try pixel(icon, 50, 2).alphaComponent < 0.05, "outside the folder stays clear")
    }

    @Test func badgeStyleMovesAndColorsTheBadge() throws {
        let service = FolderIconService.shared
        let square = NSImage(size: NSSize(width: 2000, height: 2000), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }
        let middle = try pixel(service.composedIcon(color: .blue, badge: .image(square)), 50, 57)
        #expect(middle.redComponent > 0.9 && middle.blueComponent < 0.3, "\(middle)")
        let moved = try pixel(service.composedIcon(color: .blue, badge: .image(square), style: .init(scale: 0.4, x: 0.3)), 50, 57)
        #expect(moved.blueComponent > 0.5, "\(moved)")
        let block = try pixel(service.composedIcon(color: .blue, badge: .text("█", font: "No Such Font"), style: .init(color: .green)), 50, 57)
        #expect(block.greenComponent > 0.9 && block.redComponent < 0.3, "\(block)")
    }

    @Test func exportsEveryIconSize() throws {
        let icon = try #require(FolderIconService.shared.composedIcon(color: .green, badge: .symbol("star.fill")))
        let data = try #require(FolderIconService.shared.icns(icon))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let sides = (0..<CGImageSourceGetCount(source)).compactMap { CGImageSourceCreateImageAtIndex(source, $0, nil)?.width }
        #expect(Set(sides) == [16, 32, 128, 256, 512, 1024], "got \(sides)")
    }

    @Test func symbolLibraryFindsByNameKeywordAndCategory() throws {
        let library = SymbolLibrary.shared
        #expect(library.names.count > 3000)
        #expect(library.names.count == Set(library.names).count)
        #expect(!library.names.contains("0.circle.ar"), "script versions are left out")
        #expect(!library.names.contains("airplay.audio"), "symbols reserved for Apple's products are left out")
        #expect(library.search("  STAR fill ").contains("star.fill"))
        #expect(library.search("date").contains("calendar"), "found by Apple's search words")
        #expect(library.search("zzqq").isEmpty)
        for (key, title) in SymbolLibrary.categoryTitles {
            let found = library.search("", category: key)
            #expect(!found.isEmpty && found.count < library.names.count, "\(title)")
        }
        #expect(SymbolLibrary(directory: URL(fileURLWithPath: "/nowhere")).names.isEmpty)
    }
}
