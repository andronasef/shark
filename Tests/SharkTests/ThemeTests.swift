import Foundation
import SwiftUI
import Testing
@testable import Shark

@MainActor
struct ThemeTests {
    private func makeStore() -> (ThemeStore, URL, UserDefaults) {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("themes-\(UUID().uuidString).json")
        let suite = "ThemeTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (ThemeStore(fileURL: file, defaults: defaults), file, defaults)
    }

    @Test func hexRoundTripsAndRejectsJunk() {
        #expect(Color(hex: "#BD93F9").hexString == "#BD93F9")
        #expect(Color.hexValid("#00ff7A"))
        #expect(!Color.hexValid("#12345"))
        #expect(!Color.hexValid("purple"))
    }

    @Test func builtInsHaveUniqueIDsAndValidColors() {
        let ids = SharkTheme.builtIns.map(\.id)
        #expect(Set(ids).count == ids.count)
        for theme in SharkTheme.builtIns {
            for hex in [theme.accent, theme.sidebarTop, theme.sidebarBottom, theme.content, theme.chrome,
                        theme.paneHeader, theme.selection, theme.text, theme.secondaryText, theme.separator] {
                #expect(Color.hexValid(hex), "\(theme.name) \(hex)")
            }
        }
    }

    @Test func selectedNamesStayReadable() {
        #expect(SharkTheme.dracula.selectionIsLight)
        #expect(SharkTheme.catppuccin.selectionIsLight)
        #expect(!SharkTheme.midnight.selectionIsLight)
        #expect(!SharkTheme.githubLight.selectionIsLight)
    }

    @Test func aPartialOrBrokenFileFallsBackPerField() throws {
        let json = ##"{"name":"Mine","isDark":false,"accent":"#FF0000","content":"nope","translucency":5}"##
        let theme = try JSONDecoder().decode(SharkTheme.self, from: Data(json.utf8))
        #expect(theme.name == "Mine" && !theme.isDark && theme.accent == "#FF0000")
        #expect(theme.content == SharkTheme.midnight.content)
        #expect(theme.translucency == 1)
    }

    @Test func alternateRowsAreOptionalAndSurviveAFile() throws {
        // Left out: a tint close to the content, still nil so it follows later edits of the content color.
        var theme = try JSONDecoder().decode(SharkTheme.self, from: Data(##"{"content":"#000000","text":"#FFFFFF"}"##.utf8))
        #expect(theme.alternatingRow == nil && theme.stripe == "#0D0D0D")
        theme.stripe = "#112233"
        let copy = try JSONDecoder().decode(SharkTheme.self, from: JSONEncoder().encode(theme))
        #expect(copy.alternatingRow == "#112233" && copy == theme)
    }

    @Test func stripesCoverOddRowsAndTheEmptySpaceBelow() {
        let rows = TableStripesNSView.stripes(rows: NSRange(location: 0, length: 3), count: 3,
                                              rect: { NSRect(x: 0, y: CGFloat($0) * 20, width: 100, height: 20) }, rowHeight: 20, until: 130)
        #expect(rows.map(\.minY) == [20, 60, 100])
    }

    @Test func foldersFollowTheAccentOnlyWhenAsked() {
        let (store, _, defaults) = makeStore()
        store.themeID = SharkTheme.gruvbox.id
        #expect(store.folderColor == .blue)
        store.folderColorChoice = ThemeStore.accentFolders
        #expect(store.folderColor == .orange)
        store.themeID = SharkTheme.dracula.id
        #expect(store.folderColor == .purple)
        store.folderColorChoice = "red"
        #expect(store.folderColor == .red && defaults.string(forKey: "folderColor") == "red")
        #expect(FolderIconService.FolderColor.nearest(to: .init(srgbRed: 0.55, green: 0.55, blue: 0.57, alpha: 1)) == .gray)
    }

    @Test func customThemesSaveExportImportAndDelete() throws {
        let (store, file, _) = makeStore()
        defer { try? FileManager.default.removeItem(at: file) }
        var mine = SharkTheme.dracula
        mine.id = "mine"
        mine.name = "Mine"
        store.save(mine)
        store.themeID = "mine"
        #expect(store.theme?.name == "Mine")
        #expect(ThemeStore(fileURL: file, defaults: UserDefaults(suiteName: UUID().uuidString)!).custom.map(\.id) == ["mine"])

        let exported = file.deletingLastPathComponent().appendingPathComponent("\(UUID().uuidString).sharktheme")
        defer { try? FileManager.default.removeItem(at: exported) }
        try store.export(mine, to: exported)
        let imported = try store.importTheme(from: exported)
        #expect(imported.id != "mine" && imported.name == "Mine" && store.custom.count == 2)

        store.delete(mine)
        #expect(store.themeID == ThemeStore.systemID && store.theme == nil)
    }

    @Test func seeThroughSettingOverridesOnlySeeThroughThemes() {
        let (store, _, _) = makeStore()
        store.translucency = 0.3
        store.themeID = SharkTheme.seeThrough.id
        #expect(store.theme?.translucency == 0.3)
        store.themeID = SharkTheme.nord.id
        #expect(store.theme?.translucency == nil)
    }

    @Test func aCustomSeeThroughThemeKeepsItsOwnSolidity() {
        let (store, file, _) = makeStore()
        defer { try? FileManager.default.removeItem(at: file) }
        var mine = SharkTheme.seeThrough
        mine.id = "glass"
        mine.translucency = 0.9
        store.save(mine)
        store.translucency = 0.3
        store.themeID = "glass"
        #expect(store.theme?.translucency == 0.9)
    }

    @Test func importRefusesJSONThatIsNotATheme() throws {
        let (store, file, _) = makeStore()
        let other = file.deletingLastPathComponent().appendingPathComponent("\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: other); try? FileManager.default.removeItem(at: file) }
        try Data(#"{"name": "my-app", "version": "1.0.0"}"#.utf8).write(to: other)
        #expect(throws: (any Error).self) { try store.importTheme(from: other) }
        #expect(store.custom.isEmpty)
    }

    @Test func colorsWithoutAHashAreNormalized() throws {
        let theme = try JSONDecoder().decode(SharkTheme.self, from: Data(#"{"selection": "ffd700"}"#.utf8))
        #expect(theme.selection == "#FFD700")
        #expect(theme.selectionIsLight)
    }

    @Test func oneDamagedThemeIsSkippedAndAnUnreadableFileKeptAside() throws {
        let (_, file, defaults) = makeStore()
        defer { try? FileManager.default.removeItem(at: file); try? FileManager.default.removeItem(at: file.appendingPathExtension("unreadable")) }
        try Data(#"[{"id": "ok", "name": "OK"}, null]"#.utf8).write(to: file)
        #expect(ThemeStore(fileURL: file, defaults: defaults).custom.map(\.id) == ["ok"])
        try Data("not json".utf8).write(to: file)
        #expect(ThemeStore(fileURL: file, defaults: defaults).custom.isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.appendingPathExtension("unreadable").path))
    }
}
