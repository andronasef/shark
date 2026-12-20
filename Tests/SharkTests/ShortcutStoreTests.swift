import Foundation
import SwiftUI
import Testing
@testable import Shark

@MainActor
struct ShortcutStoreTests {
    private func store() -> (ShortcutStore, UserDefaults) {
        let defaults = UserDefaults(suiteName: "ShortcutStoreTests-\(UUID().uuidString)")!
        return (ShortcutStore(defaults: defaults), defaults)
    }

    private let ctrlB = KeyboardShortcut("b", modifiers: [.command, .control])

    @Test func defaultsAreUniqueAndFreeOfReservedKeys() {
        let (store, _) = store()
        for command in MenuCommand.allCases {
            guard let shortcut = command.defaultShortcut else { continue }
            #expect(store.conflict(for: shortcut, excluding: command) == nil, "\(command)")
        }
    }

    @Test func rebindingPersistsAndCanBeReset() {
        let (first, defaults) = store()
        first.set(ctrlB, for: .newTab)
        first.set(nil, for: .closeTab)
        let reloaded = ShortcutStore(defaults: defaults)
        #expect(reloaded.shortcut(for: .newTab) == ctrlB)
        #expect(reloaded.shortcut(for: .closeTab) == nil)
        #expect(reloaded.isCustomized(.closeTab))
        reloaded.reset(.newTab)
        #expect(reloaded.shortcut(for: .newTab) == MenuCommand.newTab.defaultShortcut)
        reloaded.resetAll()
        #expect(reloaded.overrides.isEmpty)
    }

    @Test func settingTheDefaultBackIsNotACustomization() {
        let (store, _) = store()
        store.set(ctrlB, for: .newTab)
        store.set(MenuCommand.newTab.defaultShortcut, for: .newTab)
        #expect(!store.isCustomized(.newTab))
    }

    @Test func replacingAnotherCommandsKeyUnbindsIt() {
        let (store, _) = store()
        let cmdT = KeyboardShortcut("t", modifiers: .command)
        #expect(store.conflict(for: cmdT, excluding: .newFolder) == .command(.newTab))
        store.set(cmdT, for: .newFolder)
        #expect(store.shortcut(for: .newFolder) == cmdT)
        #expect(store.shortcut(for: .newTab) == nil)
        // Resetting New Tab takes ⌘T back.
        store.reset(.newTab)
        #expect(store.shortcut(for: .newTab) == cmdT)
        #expect(store.shortcut(for: .newFolder) == nil)
    }

    @Test func aNewDefaultGivesWayToAKeyTheUserChose() throws {
        let (_, defaults) = store()
        let splitKey = try #require(MenuCommand.splitRight.defaultShortcut)
        // Saved by an older Shark, before Split Right had this key: only the user's own choice is stored.
        let stored = try JSONEncoder().encode(["newTab": StoredShortcut(splitKey)] as [String: StoredShortcut?])
        defaults.set(stored, forKey: ShortcutStore.defaultsKey)
        let reloaded = ShortcutStore(defaults: defaults)
        #expect(reloaded.shortcut(for: .newTab) == splitKey)
        #expect(reloaded.shortcut(for: .splitRight) == nil)
    }

    @Test func refusesSystemReservedAndBareKeys() {
        let (store, _) = store()
        #expect(store.conflict(for: KeyboardShortcut("q", modifiers: .command)) == .system)
        #expect(store.conflict(for: KeyboardShortcut("[", modifiers: .command)) == .shark)
        #expect(store.conflict(for: KeyboardShortcut("x", modifiers: [])) == .needsModifier)
        #expect(store.conflict(for: KeyboardShortcut("x", modifiers: .shift)) == .needsModifier)
        #expect(store.conflict(for: KeyboardShortcut(.f(8), modifiers: [])) == nil)
    }

    @Test func labels() {
        #expect(ShortcutStore.label(KeyboardShortcut("n", modifiers: [.command, .shift])) == "⇧⌘N")
        #expect(ShortcutStore.label(KeyboardShortcut(.f(3), modifiers: [])) == "F3")
        #expect(ShortcutStore.label(KeyboardShortcut(.tab, modifiers: [.control, .shift])) == "⌃⇧⇥")
        #expect(ShortcutStore.label(KeyboardShortcut(.leftArrow, modifiers: .option)) == "⌥←")
    }

    #if Sparkle
    /// UI-SPEC 5: Disconnect from Server lives in Go, has no default key, and can be given one in Settings › Shortcuts.
    @Test func disconnectFromServerIsAnEditableGoCommandWithoutAKey() {
        let command = MenuCommand.disconnectFromServer
        #expect(command.menu == .go)
        #expect(command.title == "Disconnect from Server")
        #expect(command.defaultShortcut == nil)
        #expect(MenuCommand.allCases.contains(command))
        let (store, _) = store()
        #expect(store.shortcut(for: command) == nil)
        store.set(ctrlB, for: command)
        #expect(store.shortcut(for: command) == ctrlB)
    }
    #endif
}
