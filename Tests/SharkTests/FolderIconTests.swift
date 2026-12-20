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
}
