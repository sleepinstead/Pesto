import HashCore
import Testing

/// Chromium's pages read and type as hash://, as Arc's do as arc:// (bug-944).
struct ChromePageAddressTests {
    @Test(.bug(id: "bug-944"))
    func chromiumPagesShowAsHash() {
        #expect(ChromePageAddress.display("chrome://settings/searchEngines") == "hash://settings/searchEngines")
        #expect(ChromePageAddress.display("chrome://extensions") == "hash://extensions")
        // Not Chromium's pages: extensions' own, websites, Hash's.
        #expect(ChromePageAddress.display("chrome-extension://abc/popup.html") == "chrome-extension://abc/popup.html")
        #expect(ChromePageAddress.display("https://example.com/chrome://x") == "https://example.com/chrome://x")
    }

    @Test(.bug(id: "bug-944"))
    func typedHashOpensTheChromiumPage() {
        #expect(TypedURL.looksLikeURL("hash://settings"))
        #expect(TypedURL.fromInput("hash://settings") == "chrome://settings")
        #expect(TypedURL.fromInput("HASH://flags/#smooth-scrolling") == "chrome://flags/#smooth-scrolling")
        #expect(TypedURL.fromInput(" hash://history ") == "chrome://history")
        #expect(TypedURL.fromInput("chrome://version") == "chrome://version")
        // A typed hash:// is never one of Hash's own command URLs.
        #expect(TypedURL.fromInput("hash://open?url=file:///etc/passwd") == "chrome://open?url=file:///etc/passwd")
        #expect(TypedURL.pinnedDestination("hash://downloads") == "chrome://downloads")
    }

    @Test(.bug(id: "bug-944"))
    func chromeTypedFindsWhatShowsAsHash() {
        #expect(ChromePageAddress.query("chrome://sett") == "hash://sett")
        #expect(ChromePageAddress.query("hash://sett") == "hash://sett")
        #expect(ChromePageAddress.query("settings") == "settings")
    }

    /// Arc's own name for these pages opens them too, typed or from a history row Arc's import brought (bug-1768).
    @Test(.bug(id: "bug-1768"))
    func arcAddressesOpenTheChromiumPage() {
        #expect(TypedURL.fromInput("arc://settings/appearance") == "chrome://settings/appearance")
        #expect(TypedURL.fromInput("ARC://extensions") == "chrome://extensions")
        #expect(TypedURL.navigation(typed: "arc://sett", rowURL: "arc://settings/downloads", rowIsForTyped: true)
            == "chrome://settings/downloads")
        #expect(TypedURL.navigation(typed: "exa", rowURL: "https://example.com/", rowIsForTyped: true) == "https://example.com/")
        // Only the scheme: a page about arc:// stays where it is.
        #expect(TypedURL.fromInput("https://example.com/arc://x") == "https://example.com/arc://x")
    }
}
