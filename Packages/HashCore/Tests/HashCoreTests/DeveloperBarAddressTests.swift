import Testing
@testable import HashCore

struct DeveloperBarAddressTests {
    /// Arc's developer bar (bug-942): a lock over https, its red crossed-out lock over http off this Mac, and the
    /// "i" only for this Mac's own addresses.
    @Test(.bug(id: "bug-1731"))
    func glyphByURL() {
        #expect(DeveloperBarAddress.glyph(url: "https://github.com/example/hash") == .lock)
        #expect(DeveloperBarAddress.glyph(url: "http://ee.eeee.ee/") == .insecure)
        #expect(DeveloperBarAddress.glyph(url: "http://watch.example:8080/page.html") == .insecure)
        for local in ["http://localhost:3000/", "http://127.0.0.1:8080/page.html", "http://127.4.5.6/", "http://[::1]:5173/",
                      "http://app.localhost/", "http://LOCALHOST./"] {
            #expect(DeveloperBarAddress.glyph(url: local) == .info, "\(local)")
        }
        #expect(DeveloperBarAddress.glyph(url: "file:///Users/me/index.html") == .info)
        #expect(DeveloperBarAddress.glyph(url: "http://127.0.0.1.example.com/") == .insecure, "not an address, a name")
        #expect(DeveloperBarAddress.glyph(url: "http://128.0.0.1/") == .insecure)
        #expect(DeveloperBarAddress.Glyph.insecure.symbol == "lock.slash.fill")
        #expect(DeveloperBarAddress.Glyph.lock.symbol == "lock.fill")
        #expect(DeveloperBarAddress.Glyph.info.symbol == "info")
    }

    /// A 14 pt lock in a 28 pt hover box, the URL in 12 pt, no tooltip.
    @Test(.bug(id: "bug-1731"))
    func arcsSizes() {
        #expect(DeveloperBarAddress.glyphPointSize == 14)
        #expect(DeveloperBarAddress.glyphHoverBox == 28)
        #expect(DeveloperBarAddress.urlFontSize == 12)
        #expect(!DeveloperBarAddress.showsURLTooltip)
        let red = DeveloperBarAddress.insecureRed
        #expect([red.r, red.g, red.b].map { Int(($0 * 255).rounded()) } == [211, 97, 77])
    }

    /// The host and its port are bright, what is round them dim; a split pane leaves the scheme out.
    @Test func theAddressInThreeRuns() {
        func text(_ url: String, _ host: String, split: Bool = false) -> ToolbarAddressText { DeveloperBarAddress.text(url: url, host: host, inSplit: split) }
        #expect(text("http://localhost:3000/sunday", "localhost") == .init(lead: "http://", host: "localhost:3000", path: "/sunday"))
        #expect(text("http://localhost:3000/sunday", "localhost", split: true) == .init(host: "localhost:3000", path: "/sunday"))
        #expect(text("https://github.com/a?b=:80", "github.com") == .init(lead: "https://", host: "github.com", path: "/a?b=:80"))
        #expect(text("http://localhost:3000", "localhost").path.isEmpty)
    }

    /// Copy Link is in the field while it leaves the address its room.
    @Test func theFieldHasCopyLink() {
        #expect(AddressControls.developer(width: 500) == [.copyLink])
        #expect(AddressControls.developer(width: 110).isEmpty)
    }
}
