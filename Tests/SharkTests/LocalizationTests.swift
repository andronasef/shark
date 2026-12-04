import XCTest
@testable import Shark

final class LocalizationTests: XCTestCase {
    func testUnknownPreferenceUsesSystemDefault() {
        XCTAssertEqual(AppLanguage.preference("unknown"), .system)
        XCTAssertEqual(AppLanguage.preference(nil), .system)
        XCTAssertEqual(AppLanguage.preference("pt-BR"), .ptBR)
    }

    func testArabicDirectionAndLiteralIsolation() {
        XCTAssertTrue(AppLanguage.ar.isRightToLeft)
        XCTAssertFalse(AppLanguage.ja.isRightToLeft)
        XCTAssertEqual(L10n.literal("/Users/أحمد/file.jpg"), "\u{2068}/Users/أحمد/file.jpg\u{2069}")
    }

    func testEveryLanguageHasSameResourceKeysAndFormatArguments() throws {
        let english = try AppLocalization.catalog(for: .en)
        XCTAssertFalse(english.isEmpty)
        for language in AppLanguage.allCases where language != .system {
            let translated = try AppLocalization.catalog(for: language)
            XCTAssertEqual(Set(english.keys), Set(translated.keys), language.rawValue)
            XCTAssertTrue(translated.values.allSatisfy { !$0.isEmpty }, language.rawValue)
            if language != .en {
                let changed = translated.filter { english[$0.key] != $0.value }.count
                XCTAssertGreaterThan(changed, english.count / 2, "Catalog must contain translations, not English placeholders: \(language.rawValue)")
            }
            for (key, value) in english {
                XCTAssertEqual(formatTokens(value), formatTokens(translated[key] ?? ""), "\(language.rawValue): \(key)")
            }
        }
    }

    func testSystemPreferenceMatchesSupportedLanguageAndFallsBackToEnglish() {
        XCTAssertEqual(AppLocalization.resolvedLanguage(preference: .system, preferredLanguages: ["ar-EG"]), .ar)
        XCTAssertEqual(AppLocalization.resolvedLanguage(preference: .system, preferredLanguages: ["xx-ZZ"]), .en)
        XCTAssertEqual(AppLocalization.resolvedLanguage(preference: .de, preferredLanguages: ["ja"]), .de)
        XCTAssertEqual(L10n.text("missing.localization.key", language: .fr), "missing.localization.key")
        XCTAssertEqual(L10n.text("Cancel", language: .ar), "إلغاء")
    }

    func testExistingPreferenceIdentifiersRemainReadable() {
        XCTAssertEqual(DefaultStartupLocation(rawValue: "Last Session"), .lastSession)
        XCTAssertEqual(DefaultViewModeSetting(rawValue: "Details (List)"), .list)
    }

    @MainActor
    func testDynamicLanguageResolutionFromUserDefaults() {
        let original = UserDefaults.standard.string(forKey: AppLocalization.preferenceKey)
        defer {
            if let original {
                UserDefaults.standard.set(original, forKey: AppLocalization.preferenceKey)
            } else {
                UserDefaults.standard.removeObject(forKey: AppLocalization.preferenceKey)
            }
        }

        UserDefaults.standard.set(AppLanguage.ar.rawValue, forKey: AppLocalization.preferenceKey)
        XCTAssertEqual(AppLocalization.language, .ar)
        XCTAssertEqual(AppLocalization.layoutDirection, (NSApp?.userInterfaceLayoutDirection == .rightToLeft) ? .rightToLeft : .leftToRight)
        XCTAssertEqual(L10n.text("General"), "عام")

        UserDefaults.standard.set(AppLanguage.de.rawValue, forKey: AppLocalization.preferenceKey)
        XCTAssertEqual(AppLocalization.language, .de)
        XCTAssertEqual(AppLocalization.layoutDirection, .leftToRight)
        XCTAssertEqual(L10n.text("General"), "Allgemein")
    }

    /// Count-bearing strings from the SFTP phase; the English format string is the key.
    private static let pluralKeys = [
        "Uploading %d items to %@", "Downloading %d items from %@", "Moving %d items to %@",
        "%d not uploaded",
        "%d files you edited haven’t been uploaded to the server. If you quit now, the changes are lost.",
        "Delete %d items permanently?", "Delete %d Items Permanently…",
    ]

    private func pluralTable(_ language: AppLanguage) throws -> [String: [String: Any]] {
        let url = try XCTUnwrap(AppLocalization.bundle(for: language).url(forResource: "Localizable", withExtension: "stringsdict"), language.rawValue)
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: [String: Any]])
    }

    func testPluralKeysMatchAcrossLanguages() throws {
        let english = try pluralTable(.en)
        for key in Self.pluralKeys { XCTAssertNotNil(english[key], "en is missing \(key)") }
        for language in AppLanguage.allCases where language != .system {
            let table = try pluralTable(language)
            XCTAssertEqual(Set(table.keys), Set(english.keys), language.rawValue)
            let bundle = AppLocalization.bundle(for: language)
            let locale = Locale(identifier: language.rawValue)
            for key in Self.pluralKeys {
                let value = try XCTUnwrap((table[key]?["value"]) as? [String: String], "\(language.rawValue): \(key)")
                XCTAssertNotNil(value["other"], "\(language.rawValue) needs an other form: \(key)")
                if language == .ar {
                    for category in ["zero", "one", "two", "few", "many", "other"] { XCTAssertNotNil(value[category], "ar \(category): \(key)") }
                }
                let format = bundle.localizedString(forKey: key, value: key, table: nil)
                for count in [1, 2, 5] {
                    let result = key.contains("%@")
                        ? String(format: format, locale: locale, count, "host")
                        : String(format: format, locale: locale, count)
                    XCTAssertFalse(result.isEmpty, "\(language.rawValue) \(count): \(key)")
                    let digits = [String(count), NumberFormatter.localizedString(from: NSNumber(value: count), number: .none)]
                    XCTAssertTrue(digits.contains { result.contains($0) }, "\(language.rawValue) \(count) lost its number: \(result)")
                    if key.contains("%@") { XCTAssertTrue(result.contains("host"), "\(language.rawValue) lost its server: \(result)") }
                    if language != .en { XCTAssertNotEqual(result, key, "\(language.rawValue) is untranslated: \(key)") }
                }
            }
        }
    }

    func testPluralFormsFollowEachLanguagesRules() throws {
        func text(_ key: String, _ count: Int, _ language: AppLanguage) -> String {
            String(format: AppLocalization.bundle(for: language).localizedString(forKey: key, value: key, table: nil),
                   locale: Locale(identifier: language.rawValue), count)
        }
        XCTAssertEqual(text("Delete %d items permanently?", 1, .en), "Delete 1 item permanently?")
        XCTAssertEqual(text("Delete %d items permanently?", 3, .en), "Delete 3 items permanently?")
        XCTAssertEqual(text("%d files you edited haven’t been uploaded to the server. If you quit now, the changes are lost.", 1, .en),
                       "1 file you edited hasn’t been uploaded to the server. If you quit now, the change is lost.")
        XCTAssertEqual(text("%d not uploaded", 3, .en), "3 not uploaded")
    }

    /// Fails when a string literal shown to users has no entry in the English catalog, so a new
    /// feature cannot ship untranslated. Literals with interpolation or no letters are skipped.
    func testSourceKeysAreInCatalog() throws {
        // Debug-only menu, a proper noun and a key-cap: deliberately not translated.
        let exempt: Set<String> = [
            "Debug", "Show Welcome", "Show What’s New", "Show What’s New on Next Launch",
            "Show Rating Prompt", "Show Share Prompt", "Open Features Page", "SHA-256", "esc",
        ]
        var known = Set(try AppLocalization.catalog(for: .en).keys)
        known.formUnion(try pluralTable(.en).keys)

        let call = try NSRegularExpression(
            pattern: #"(?:L10n\.text|L10n\.format|\bText|\bButton|\bLabel|\bToggle|\bMenu|\bSection|\bCommandMenu|\bSidebarSectionGroup|\.help)\(\s*"((?:[^"\\\n]|\\.)*)""#)
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let sources = root.appendingPathComponent("Sources/Shark")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var missing: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            for match in call.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                var literal = String(text[Range(match.range(at: 1), in: text)!])
                if literal.contains("\\(") || !literal.contains(where: \.isLetter) { continue }
                literal = literal.replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\n", with: "\n")
                    .replacingOccurrences(of: "\\\\", with: "\\")
                if exempt.contains(literal) || known.contains(literal) { continue }
                missing.append("\(url.lastPathComponent): \(literal)")
            }
        }
        XCTAssertTrue(missing.isEmpty, "Add these to every Localizable.strings:\n" + missing.sorted().joined(separator: "\n"))
    }

    private func formatTokens(_ value: String) -> [String] {
        let expression = try! NSRegularExpression(pattern: "%[0-9$.*]*[d@fslu]")
        return expression.matches(in: value, range: NSRange(value.startIndex..., in: value)).map {
            String(value[Range($0.range, in: value)!])
        }.sorted()
    }

    func testRelaunchTargetsTheEnclosingAppBundleOrTheExecutable() {
        let app = URL(fileURLWithPath: "/Applications/Shark.app")
        XCTAssertEqual(AppLocalization.relaunchTarget(bundleURL: app, executableURL: nil), app)
        let bare = URL(fileURLWithPath: "/tmp/build/debug")
        let exec = bare.appendingPathComponent("Shark")
        XCTAssertEqual(AppLocalization.relaunchTarget(bundleURL: bare, executableURL: exec), exec)
    }

    func testRelaunchWaitsForThisProcessAndQuotesThePath() {
        let args = AppLocalization.relaunchScript(pid: 4242, target: URL(fileURLWithPath: "/Apps/My Shark.app"))
        XCTAssertEqual(args.first, "-c")
        XCTAssertTrue(args[1].contains("kill -0 4242"), "reopen only after this process exits")
        XCTAssertTrue(args[1].contains("/usr/bin/open \"$1\""))
        XCTAssertEqual(args.last, "/Apps/My Shark.app", "path is passed as an argument, never spliced into the script")
    }
}
