import Foundation
import PestoCore
import Testing

/// What the toolbar's address reads with and without "Show Full URL" (bug-88, bug-2000).
struct ToolbarAddressTextTests {
    /// Off, the bar reads the host only, as Arc's does (bug-88).
    @Test(.bug(id: "bug-2000"))
    func offReadsTheHostOnly() {
        #expect(ToolbarAddressText.make(url: "https://www.example.com/a?b=1", host: "example.com", showsFullURL: false)
            == ToolbarAddressText(host: "example.com"))
    }

    /// On, the bar reads the whole address: scheme, `www.`, port, path and query, the host bright between them. It
    /// read the command bar's short form, which drops the scheme and `www.` (`example.com/?utm=1`) and stops at 70
    /// characters (bug-2000).
    @Test(.bug(id: "bug-2000"))
    func onReadsTheWholeAddress() {
        #expect(ToolbarAddressText.make(url: "https://www.example.com/?utm=1", host: "example.com", showsFullURL: true)
            == ToolbarAddressText(lead: "https://www.", host: "example.com", path: "/?utm=1"))
        #expect(ToolbarAddressText.make(url: "http://localhost:3000/x#y", host: "localhost", showsFullURL: true)
            == ToolbarAddressText(lead: "http://", host: "localhost", path: ":3000/x#y"))
        let long = "https://github.com/example/pesto/issues?q=is:issue+full+url+" + String(repeating: "a", count: 80)
        #expect(ToolbarAddressText.make(url: long, host: "github.com", showsFullURL: true).path
            == String(long.dropFirst("https://github.com".count)), "nothing cut at 70 characters")
    }

    /// A Chromium page reads under `pesto://`, with its name as the host: `pesto://extensions`, where the bar read
    /// `extensions` as with the switch off (bug-2000).
    @Test(.bug(id: "bug-2000"))
    func aChromePageReadsUnderPesto() {
        #expect(ToolbarAddressText.make(url: "chrome://extensions", host: "extensions", showsFullURL: true)
            == ToolbarAddressText(lead: "pesto://", host: "extensions"))
    }

    /// The host is found after the scheme only, and an address it isn't in reads whole and bright, never cut to the host.
    @Test(.bug(id: "bug-2000"))
    func anAddressWithoutTheHostReadsWhole() {
        #expect(ToolbarAddressText.make(url: "https://https.dev/", host: "https.dev", showsFullURL: true)
            == ToolbarAddressText(lead: "https://", host: "https.dev", path: "/"))
        #expect(ToolbarAddressText.make(url: "https://example.com/a", host: "example.org", showsFullURL: true)
            == ToolbarAddressText(host: "https://example.com/a"))
        #expect(ToolbarAddressText.make(url: "about:blank", host: "", showsFullURL: true)
            == ToolbarAddressText(host: "about:blank"))
    }
}
