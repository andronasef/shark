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
}
