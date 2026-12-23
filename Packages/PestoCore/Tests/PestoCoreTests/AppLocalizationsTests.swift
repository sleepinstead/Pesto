import Foundation
import Testing

/// The languages Pesto's bundle declares (`CFBundleLocalizations` in resources/Info.plist) decide the language macOS
/// shows its own parts of Pesto in: the open and save panels a page's upload or a download brings up, and the menu
/// items macOS adds. Arc's bundle carries one `.lproj` per Chromium locale, so those follow the Mac's language
/// while Arc's own words stay English. Pesto declared only English, and with macOS in Chinese its panels' sidebar
/// still said Desktop, Applications, Downloads (bug-2077).
struct AppLocalizationsTests {
    static let declared: [String] = {
        let plist = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("resources/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return [] }
        return dict["CFBundleLocalizations"] as? [String] ?? []
    }()

    /// The language macOS picks for Pesto's bundle, as it does at launch, for the Mac's languages most wanted first.
    static func bundleLanguage(_ preferred: [String]) -> String? {
        Bundle.preferredLocalizations(from: declared, forPreferences: preferred).first
    }

    // What Arc 1.178's bundle resolves for the same macOS languages: the language Chromium has, else English.
    static let languages: [([String], String)] = [
        (["zh-Hans-CN"], "zh-CN"),
        (["zh-Hant-TW"], "zh-TW"),
        (["ja-JP"], "ja"),
        (["de-DE"], "de"),
        (["da-DK"], "da"),
        (["pt-BR"], "pt-BR"),
        (["es-MX"], "es-419"),
        (["en-DK", "da-DK"], "en-GB"),
        (["en-US"], "en"),
        // A language Chromium has no translation for falls through to the next one.
        (["is-IS", "fr-FR"], "fr"),
    ]

    @Test(.bug(id: "bug-2077"), arguments: languages)
    func macOSsOwnPartsFollowTheMacsLanguage(preferred: [String], language: String) {
        #expect(Self.bundleLanguage(preferred) == language)
    }

    /// Every language Chromium ships a translation for, once each, as Arc's bundle declares them.
    @Test(.bug(id: "bug-2077"))
    func declaresEveryChromiumLanguage() {
        #expect(Self.declared.count == 55)
        #expect(Set(Self.declared).count == Self.declared.count)
    }
}
