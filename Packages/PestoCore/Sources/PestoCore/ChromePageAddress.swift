import Foundation

/// Chromium's own pages under Pesto's name, as Arc shows its `arc://` (bug-944): `chrome://settings` reads
/// `pesto://settings` wherever Pesto writes an address, and `pesto://settings` typed in the command bar opens it. Only
/// what is shown and what is typed change: the page is still Chromium's `chrome://` one, and a typed `pesto://` never
/// reaches Pesto's own command URLs (pesto://open, the tests), which pages and typing can't use (2026-10-27).
public enum ChromePageAddress {
    public static let chromePrefix = "chrome://"
    public static let pestoPrefix = "pesto://"

    /// `url` as Pesto shows it: a Chromium page under `pesto://`, a Punycode host in Unicode where that is safe
    /// (IDNDisplay, bug-1148), anything else as it is.
    public static func display(_ url: String) -> String {
        if let tour = WelcomeTour.display(url) { return tour }
        guard url.lowercased().hasPrefix(chromePrefix) else { return IDNDisplay.url(url) }
        return pestoPrefix + url.dropFirst(chromePrefix.count)
    }

    public static let arcPrefix = "arc://"

    /// Typed `pesto://<page>` is the Chromium page's address, and so is Arc's `arc://<page>` (bug-1768): an address from Arc's
    /// history or from habit opens the same page. Anything else is left to the rest of the typed-URL rules.
    public static func typed(_ text: String) -> String {
        if let tour = WelcomeTour.typed(text) { return tour }
        let lower = text.lowercased()
        if lower.hasPrefix(pestoPrefix) { return chromePrefix + text.dropFirst(pestoPrefix.count) }
        if lower.hasPrefix(arcPrefix) { return chromePrefix + text.dropFirst(arcPrefix.count) }
        return text
    }

    /// The command bar's query matched against shown addresses: a typed `chrome://` finds what shows as `pesto://`.
    public static func query(_ q: String) -> String {
        q.lowercased().hasPrefix(chromePrefix) ? pestoPrefix + q.dropFirst(chromePrefix.count) : q
    }
}
