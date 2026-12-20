import SwiftUI
import AppKit
import Observation

/// A menu command whose key equivalent the user can change in Settings › Shortcuts.
/// `title` is the menu item's English localization key, so the list reuses the menu's translations.
enum MenuCommand: String, CaseIterable, Identifiable {
    // File
    case newTab, newFolder, newFile, openSelected, moveToTrash, print, closeTab, closeWindow
    // Edit
    case undo, redo, cut, copy, paste, selectAll, rename, find, searchThisMac
    // View
    case commandPalette, asIcons, asList, asColumns, asGallery, asDiskUsage, asMosaic, togglePathBar, toggleSplit, splitRight, splitDown, closePane, nextPane, toggleTerminal
    case toggleHiddenFiles, zoomIn, zoomOut, actualSize, useAsDefaults, share, airDrop, saveSmartFolder, customizeToolbar
    // Go
    case back, forward, enclosingFolder, focusAddressBar, goToFolder, home, desktop, documents, downloads
    case applications, computer, connectToServer
    #if Sparkle
    case disconnectFromServer
    #endif
    // Tab
    case reopenClosedTab, nextTab, previousTab, moveTabLeft, moveTabRight
    case selectTab1, selectTab2, selectTab3, selectTab4, selectTab5, selectTab6, selectTab7, selectTab8, selectLastTab
    case pinTab, duplicateTab, lockTab, copyPath, saveTabsAsGroup
    // Help
    case sharkHelp

    enum Menu: String, CaseIterable { case file = "File", edit = "Edit", view = "View", go = "Go", tab = "Tab", help = "Help" }

    var id: String { rawValue }

    var menu: Menu {
        switch self {
        case .newTab, .newFolder, .newFile, .openSelected, .moveToTrash, .print, .closeTab, .closeWindow: .file
        case .undo, .redo, .cut, .copy, .paste, .selectAll, .rename, .find, .searchThisMac: .edit
        case .commandPalette, .asIcons, .asList, .asColumns, .asGallery, .asDiskUsage, .asMosaic, .togglePathBar, .toggleSplit, .splitRight, .splitDown, .closePane, .nextPane, .toggleTerminal,
             .toggleHiddenFiles, .zoomIn, .zoomOut, .actualSize, .useAsDefaults, .share, .airDrop, .saveSmartFolder, .customizeToolbar: .view
        case .back, .forward, .enclosingFolder, .focusAddressBar, .goToFolder, .home, .desktop, .documents, .downloads,
             .applications, .computer, .connectToServer: .go
        case .sharkHelp: .help
        #if Sparkle
        case .disconnectFromServer: .go
        #endif
        default: .tab
        }
    }

    var title: String {
        switch self {
        case .newTab: "New Tab"
        case .newFolder: "New Folder"
        case .newFile: "New File"
        case .openSelected: "Open Selected"
        case .moveToTrash: "Move to Trash"
        case .print: "Print…"
        case .closeTab: "Close Tab"
        case .closeWindow: "Close Window"
        case .undo: "Undo"
        case .redo: "Redo"
        case .cut: "Cut"
        case .copy: "Copy"
        case .paste: "Paste"
        case .selectAll: "Select All"
        case .rename: "Rename"
        case .find: "Find…"
        case .searchThisMac: "Search This Mac…"
        case .commandPalette: "Command Palette..."
        case .asIcons: "as Icons"
        case .asList: "as List"
        case .asColumns: "as Columns"
        case .asGallery: "as Gallery"
        case .asDiskUsage: "as Disk Usage"
        case .asMosaic: "as Mosaic"
        case .togglePathBar: "Show Path Bar"
        case .toggleSplit: "Toggle Dual Split View"
        case .splitRight: "Split Right"
        case .splitDown: "Split Down"
        case .closePane: "Close Pane"
        case .nextPane: "Next Pane"
        case .toggleTerminal: "Toggle Terminal Drawer"
        case .toggleHiddenFiles: "Show Hidden Files"
        case .zoomIn: "Zoom In"
        case .zoomOut: "Zoom Out"
        case .actualSize: "Actual Size"
        case .useAsDefaults: "Use as Defaults"
        case .share: "Share…"
        case .airDrop: "AirDrop…"
        case .saveSmartFolder: "Save Search as Smart Folder…"
        case .customizeToolbar: "Customize Toolbar…"
        case .back: "Back"
        case .forward: "Forward"
        case .enclosingFolder: "Enclosing Folder"
        case .focusAddressBar: "Focus Address Bar"
        case .goToFolder: "Go to Folder..."
        case .home: "Home"
        case .desktop: "Desktop"
        case .documents: "Documents"
        case .downloads: "Downloads"
        case .applications: "Applications"
        case .computer: "Computer"
        case .connectToServer: "Connect to Server…"
        #if Sparkle
        case .disconnectFromServer: "Disconnect from Server"
        #endif
        case .reopenClosedTab: "Reopen Closed Tab"
        case .nextTab: "Show Next Tab"
        case .previousTab: "Show Previous Tab"
        case .moveTabLeft: "Move Tab Left"
        case .moveTabRight: "Move Tab Right"
        case .selectTab1: "Select Tab 1"
        case .selectTab2: "Select Tab 2"
        case .selectTab3: "Select Tab 3"
        case .selectTab4: "Select Tab 4"
        case .selectTab5: "Select Tab 5"
        case .selectTab6: "Select Tab 6"
        case .selectTab7: "Select Tab 7"
        case .selectTab8: "Select Tab 8"
        case .selectLastTab: "Select Last Tab"
        case .pinTab: "Pin Tab"
        case .duplicateTab: "Duplicate Tab"
        case .lockTab: "Lock Tab"
        case .copyPath: "Copy Path"
        case .saveTabsAsGroup: "Save Tabs as Group..."
        case .sharkHelp: "Shark Help"
        }
    }

    var defaultShortcut: KeyboardShortcut? {
        let cmd = EventModifiers.command, shiftCmd: EventModifiers = [.command, .shift], optCmd: EventModifiers = [.command, .option]
        switch self {
        case .newTab: return KeyboardShortcut("t", modifiers: cmd)
        case .newFolder: return KeyboardShortcut("n", modifiers: shiftCmd)
        case .openSelected: return KeyboardShortcut("o", modifiers: cmd)
        case .moveToTrash: return KeyboardShortcut(.delete, modifiers: cmd)
        case .print: return KeyboardShortcut("p", modifiers: cmd)
        case .closeTab: return KeyboardShortcut("w", modifiers: cmd)
        case .closeWindow: return KeyboardShortcut("w", modifiers: shiftCmd)
        case .undo: return KeyboardShortcut("z", modifiers: cmd)
        case .redo: return KeyboardShortcut("z", modifiers: shiftCmd)
        case .cut: return KeyboardShortcut("x", modifiers: cmd)
        case .copy: return KeyboardShortcut("c", modifiers: cmd)
        case .paste: return KeyboardShortcut("v", modifiers: cmd)
        case .selectAll: return KeyboardShortcut("a", modifiers: cmd)
        case .rename: return KeyboardShortcut(.f(2), modifiers: [])
        case .find: return KeyboardShortcut("f", modifiers: cmd)
        case .searchThisMac: return KeyboardShortcut("f", modifiers: optCmd)
        case .commandPalette: return KeyboardShortcut("k", modifiers: cmd)
        case .asIcons: return KeyboardShortcut("1", modifiers: cmd)
        case .asList: return KeyboardShortcut("2", modifiers: cmd)
        case .asColumns: return KeyboardShortcut("3", modifiers: cmd)
        case .asGallery: return KeyboardShortcut("4", modifiers: cmd)
        case .asDiskUsage: return KeyboardShortcut("5", modifiers: cmd)
        case .asMosaic: return KeyboardShortcut("6", modifiers: cmd)
        case .togglePathBar: return KeyboardShortcut("p", modifiers: optCmd)
        case .toggleSplit: return KeyboardShortcut(.f(3), modifiers: [])
        case .splitRight: return KeyboardShortcut("d", modifiers: cmd)
        case .splitDown: return KeyboardShortcut("d", modifiers: [.command, .option, .shift])
        case .closePane: return KeyboardShortcut("w", modifiers: optCmd)
        case .nextPane: return KeyboardShortcut(.f(6), modifiers: [])
        case .toggleTerminal: return KeyboardShortcut(.f(4), modifiers: [])
        case .toggleHiddenFiles: return KeyboardShortcut(".", modifiers: shiftCmd)
        case .zoomIn: return KeyboardShortcut("+", modifiers: cmd)
        case .zoomOut: return KeyboardShortcut("-", modifiers: cmd)
        case .actualSize: return KeyboardShortcut("0", modifiers: cmd)
        case .back: return KeyboardShortcut(.leftArrow, modifiers: .option)
        case .forward: return KeyboardShortcut(.rightArrow, modifiers: .option)
        case .enclosingFolder: return KeyboardShortcut(.upArrow, modifiers: cmd)
        case .focusAddressBar: return KeyboardShortcut("l", modifiers: cmd)
        case .goToFolder: return KeyboardShortcut("g", modifiers: shiftCmd)
        case .home: return KeyboardShortcut("h", modifiers: shiftCmd)
        case .desktop: return KeyboardShortcut("d", modifiers: shiftCmd)
        case .documents: return KeyboardShortcut("o", modifiers: shiftCmd)
        case .downloads: return KeyboardShortcut("l", modifiers: optCmd)
        case .applications: return KeyboardShortcut("a", modifiers: shiftCmd)
        case .computer: return KeyboardShortcut("c", modifiers: shiftCmd)
        case .connectToServer: return KeyboardShortcut("k", modifiers: shiftCmd)
        case .reopenClosedTab: return KeyboardShortcut("t", modifiers: shiftCmd)
        case .nextTab: return KeyboardShortcut(.tab, modifiers: .control)
        case .previousTab: return KeyboardShortcut(.tab, modifiers: [.control, .shift])
        case .moveTabLeft: return KeyboardShortcut(.leftArrow, modifiers: [.command, .option, .shift])
        case .moveTabRight: return KeyboardShortcut(.rightArrow, modifiers: [.command, .option, .shift])
        case .selectTab1: return KeyboardShortcut("1", modifiers: optCmd)
        case .selectTab2: return KeyboardShortcut("2", modifiers: optCmd)
        case .selectTab3: return KeyboardShortcut("3", modifiers: optCmd)
        case .selectTab4: return KeyboardShortcut("4", modifiers: optCmd)
        case .selectTab5: return KeyboardShortcut("5", modifiers: optCmd)
        case .selectTab6: return KeyboardShortcut("6", modifiers: optCmd)
        case .selectTab7: return KeyboardShortcut("7", modifiers: optCmd)
        case .selectTab8: return KeyboardShortcut("8", modifiers: optCmd)
        case .selectLastTab: return KeyboardShortcut("9", modifiers: optCmd)
        case .sharkHelp: return KeyboardShortcut("?", modifiers: cmd)
        default: return nil
        }
    }
}

extension KeyEquivalent {
    /// F1–F20 as SwiftUI key equivalents (AppKit's private-use function-key characters).
    static func f(_ n: Int) -> KeyEquivalent {
        KeyEquivalent(Character(UnicodeScalar(NSF1FunctionKey + n - 1)!))
    }
}

/// The user's shortcut overrides. A missing entry means the default; an entry of `nil` means unbound.
@MainActor @Observable
final class ShortcutStore {
    static let shared = ShortcutStore()

    static let defaultsKey = "shortcuts.overrides"

    enum Conflict: Equatable {
        case command(MenuCommand)
        /// A key Shark keeps for itself: in-view keys and fixed alternates such as ⌘[.
        case shark
        /// A key macOS or every app uses (⌘Q, ⌘H, ⌘Space…).
        case system
        /// Plain keys and Shift-only keys would break typing and type-to-select.
        case needsModifier
    }

    private(set) var overrides: [MenuCommand: KeyboardShortcut?]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = (defaults.data(forKey: Self.defaultsKey))
            .flatMap { try? JSONDecoder().decode([String: StoredShortcut?].self, from: $0) } ?? [:]
        var overrides: [MenuCommand: KeyboardShortcut?] = [:]
        for (key, value) in stored {
            if let command = MenuCommand(rawValue: key) { overrides[command] = value?.shortcut }
        }
        // A key the user gave one command wins over a default a newer Shark added for another (⌘D for Split Right
        // after the user put it on something else): that default starts unbound instead of sharing the key.
        let chosen = overrides.values.compactMap { $0 }
        for command in MenuCommand.allCases where overrides[command] == nil {
            if let key = command.defaultShortcut, chosen.contains(key) { overrides[command] = .some(nil) }
        }
        self.overrides = overrides
    }

    func shortcut(for command: MenuCommand) -> KeyboardShortcut? {
        if let override = overrides[command] { return override }
        return command.defaultShortcut
    }

    func isCustomized(_ command: MenuCommand) -> Bool { overrides[command] != nil }

    /// Binds `shortcut` (or nothing) to `command`. Replacing another command's key leaves that one unbound.
    func set(_ shortcut: KeyboardShortcut?, for command: MenuCommand) {
        if let shortcut, case .command(let other) = conflict(for: shortcut, excluding: command) {
            assign(nil, to: other)
        }
        assign(shortcut, to: command)
        save()
    }

    func reset(_ command: MenuCommand) {
        guard let current = command.defaultShortcut else { overrides[command] = nil; save(); return }
        // Getting the default back takes it from whichever command holds it now.
        if case .command(let other) = conflict(for: current, excluding: command) { assign(nil, to: other) }
        overrides[command] = nil
        save()
    }

    func resetAll() {
        overrides = [:]
        save()
    }

    func conflict(for shortcut: KeyboardShortcut, excluding command: MenuCommand? = nil) -> Conflict? {
        let key = shortcut.key.character, mods = shortcut.modifiers
        let isFunctionKey = (NSF1FunctionKey...NSF35FunctionKey).contains(Int(key.unicodeScalars.first?.value ?? 0))
        if !isFunctionKey && mods.subtracting(.shift).isEmpty { return .needsModifier }
        if Self.system.contains(where: { $0 == shortcut }) { return .system }
        if Self.reserved.contains(where: { $0 == shortcut }) { return .shark }
        for other in MenuCommand.allCases where other != command && self.shortcut(for: other) == shortcut {
            return .command(other)
        }
        return nil
    }

    private func assign(_ shortcut: KeyboardShortcut?, to command: MenuCommand) {
        overrides[command] = shortcut == command.defaultShortcut ? nil : .some(shortcut)
    }

    private func save() {
        let stored = Dictionary(uniqueKeysWithValues: overrides.map { ($0.key.rawValue, $0.value.map(StoredShortcut.init)) })
        defaults.set(try? JSONEncoder().encode(stored), forKey: Self.defaultsKey)
    }

    private static let system: [KeyboardShortcut] = [
        KeyboardShortcut("q", modifiers: .command), KeyboardShortcut("h", modifiers: .command),
        KeyboardShortcut("h", modifiers: [.command, .option]), KeyboardShortcut("m", modifiers: .command),
        KeyboardShortcut(",", modifiers: .command), KeyboardShortcut("`", modifiers: .command),
        KeyboardShortcut(.tab, modifiers: .command), KeyboardShortcut(.space, modifiers: .command),
        KeyboardShortcut(.space, modifiers: [.command, .option]), KeyboardShortcut(.escape, modifiers: [.command, .option]),
        KeyboardShortcut("f", modifiers: [.command, .control]),
    ]

    /// Keys Shark always uses: the in-view keys and fixed alternates (ContentView, DirectoryView).
    private static let reserved: [KeyboardShortcut] = [
        KeyboardShortcut("[", modifiers: .command), KeyboardShortcut("]", modifiers: .command),
        KeyboardShortcut("[", modifiers: [.command, .shift]), KeyboardShortcut("]", modifiers: [.command, .shift]),
        KeyboardShortcut("s", modifiers: [.command, .shift]), KeyboardShortcut("p", modifiers: [.command, .shift]),
        KeyboardShortcut("r", modifiers: [.command, .shift]), KeyboardShortcut("i", modifiers: [.command, .option]),
        KeyboardShortcut("`", modifiers: .control), KeyboardShortcut(.f(11), modifiers: []),
        KeyboardShortcut("=", modifiers: .command), KeyboardShortcut(.downArrow, modifiers: .command),
        KeyboardShortcut(.upArrow, modifiers: .option), KeyboardShortcut("d", modifiers: .option),
    ]

    /// Readable form for menus, Settings and the command palette, e.g. "⇧⌘N", "F3", "⌃⇥".
    static func label(_ shortcut: KeyboardShortcut) -> String {
        let m = shortcut.modifiers
        var text = ""
        if m.contains(.control) { text += "⌃" }
        if m.contains(.option) { text += "⌥" }
        if m.contains(.shift) { text += "⇧" }
        if m.contains(.command) { text += "⌘" }
        return text + keyLabel(shortcut.key)
    }

    static func keyLabel(_ key: KeyEquivalent) -> String {
        switch key {
        case .upArrow: return "↑"
        case .downArrow: return "↓"
        case .leftArrow: return "←"
        case .rightArrow: return "→"
        case .tab: return "⇥"
        case .return: return "↩"
        case .delete: return "⌫"
        case .deleteForward: return "⌦"
        case .escape: return "⎋"
        case .space: return L10n.text("Space")
        case .home: return "↖"
        case .end: return "↘"
        case .pageUp: return "⇞"
        case .pageDown: return "⇟"
        default:
            let value = Int(key.character.unicodeScalars.first?.value ?? 0)
            if (NSF1FunctionKey...NSF35FunctionKey).contains(value) { return "F\(value - NSF1FunctionKey + 1)" }
            return String(key.character).uppercased()
        }
    }

    func label(for command: MenuCommand) -> String? {
        shortcut(for: command).map(Self.label)
    }
}

/// UserDefaults form of a shortcut: the key's character and the modifier bits.
struct StoredShortcut: Codable, Equatable {
    var key: String
    var modifiers: Int

    init(_ shortcut: KeyboardShortcut) {
        key = String(shortcut.key.character)
        modifiers = shortcut.modifiers.rawValue
    }

    var shortcut: KeyboardShortcut? {
        guard let character = key.first else { return nil }
        return KeyboardShortcut(KeyEquivalent(character), modifiers: EventModifiers(rawValue: modifiers))
    }
}

extension View {
    /// The user's key equivalent for `command`, read from Settings › Shortcuts.
    func shortcut(_ command: MenuCommand) -> some View {
        keyboardShortcut(ShortcutStore.shared.shortcut(for: command))
    }

    /// An in-view duplicate of a menu command's default key. It steps aside once the user rebinds the
    /// command, so the old key is free to give to something else.
    func defaultAlias(of command: MenuCommand, _ key: KeyEquivalent, modifiers: EventModifiers) -> some View {
        keyboardShortcut(ShortcutStore.shared.isCustomized(command) ? nil : KeyboardShortcut(key, modifiers: modifiers))
    }
}
