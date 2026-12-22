import Foundation

/// Every SF Symbol of the running macOS, with Apple's search words and categories, read from the list macOS keeps
/// for itself. When that list is missing or unreadable it is empty, and the picker offers only its own short set.
struct SymbolLibrary: Sendable {
    static let shared = SymbolLibrary(directory: URL(fileURLWithPath: "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources"))

    let names: [String]
    private let categories: [String: Set<String>]
    private let keywords: [String: String]

    /// Apple's category keys in the order SF Symbols lists them, with the title Shark shows.
    static let categoryTitles: [(key: String, title: String)] = [
        ("communication", "Communication"), ("weather", "Weather"), ("maps", "Maps"),
        ("objectsandtools", "Objects & Tools"), ("devices", "Devices"), ("cameraandphotos", "Camera & Photos"),
        ("gaming", "Gaming"), ("connectivity", "Connectivity"), ("transportation", "Transportation"),
        ("automotive", "Automotive"), ("accessibility", "Accessibility"), ("privacyandsecurity", "Privacy & Security"),
        ("human", "People"), ("home", "Household"), ("fitness", "Fitness"), ("nature", "Nature"),
        ("editing", "Editing"), ("textformatting", "Text Formatting"), ("media", "Media"), ("keyboard", "Keyboard"),
        ("commerce", "Commerce"), ("time", "Time"), ("health", "Health"), ("shapes", "Shapes"),
        ("arrows", "Arrows"), ("indices", "Letters & Numbers"), ("math", "Math"),
    ]

    /// A symbol's versions for one script. AppKit picks the right one from the plain name, so they are not listed.
    private static let scripts: Set<Substring> = [
        "ar", "bn", "el", "gu", "he", "hi", "ja", "km", "kn", "ko", "ml", "mni", "mr", "my", "or", "pa", "rtl",
        "ru", "sat", "si", "ta", "te", "th", "traditional", "zh",
    ]

    init(directory: URL) {
        func plist<T>(_ name: String, as type: T.Type) -> T? {
            guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)) else { return nil }
            return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? T
        }
        let all = plist("symbol_order.plist", as: [String].self) ?? []
        // Symbols Apple reserves for its own products (AirPlay, iCloud, Face ID…).
        let reserved = plist("symbol_restrictions.strings", as: [String: String].self) ?? [:]
        let known = Set(all)
        names = all.filter { name in
            guard reserved[name] == nil else { return false }
            guard let dot = name.lastIndex(of: "."), Self.scripts.contains(name[name.index(after: dot)...]) else { return true }
            return !known.contains(String(name[..<dot]))
        }
        categories = (plist("symbol_categories.plist", as: [String: [String]].self) ?? [:]).mapValues(Set.init)
        keywords = (plist("symbol_search.plist", as: [String: [String]].self) ?? [:]).mapValues { $0.joined(separator: " ").lowercased() }
    }

    /// Symbols of `category` (nil: all) whose name or search words hold every word of `query`.
    func search(_ query: String, category: String? = nil) -> [String] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace)
        return names.filter { name in
            if let category, categories[name]?.contains(category) != true { return false }
            return words.allSatisfy { name.contains($0) || keywords[name]?.contains($0) == true }
        }
    }
}
