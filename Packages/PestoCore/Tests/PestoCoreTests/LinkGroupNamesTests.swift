import PestoCore
import Foundation
import Testing

/// A folder ⌘-clicked links make takes its site's name (bug-999; 4 Dec 2026).
struct LinkGroupNamesTests {
    /// A group ⌘-clicked links make is named after the site they came from: Arc's name for it when it has one, otherwise
    /// the address as people read it, without www.
    @Test(.bug(id: "bug-999"))
    func aNewGroupIsNamedAfterItsSite() {
        #expect(LinkGroupNames.siteName(url: "https://www.youtube.com/watch?v=abc") == "YouTube")
        #expect(LinkGroupNames.siteName(url: "https://m.youtube.com/") == "YouTube")
        #expect(LinkGroupNames.siteName(url: "https://www.amazon.com/s?k=PIAA+94045") == "Amazon")
        #expect(LinkGroupNames.siteName(url: "https://mail.google.com/mail/u/0/#inbox") == "Gmail", "the most specific of Arc's names")
        #expect(LinkGroupNames.siteName(url: "https://github.com/example/pesto") == "GitHub")
        #expect(LinkGroupNames.siteName(url: "https://www.nytimes.com/wirecutter/toasters") == "nytimes.com")
        #expect(LinkGroupNames.siteName(url: "https://news.bbc.co.uk/sport") == "bbc.co.uk", "a country's second level kept")
        #expect(LinkGroupNames.siteName(url: "https://WWW.Example-Shop.DE./x") == "example-shop.de")
        #expect(LinkGroupNames.siteName(url: "http://xn--90afbaegsvtbbvj3lm.xn--p1ai/") == "мысдобройодежды.рф")
        #expect(LinkGroupNames.newGroupName(sourceURL: "https://www.youtube.com/", otherwise: "Group 3") == "YouTube")
    }

    /// A page that isn't a site keeps Dia's "Group N".
    @Test(.bug(id: "bug-999"))
    func aPageWithoutASiteKeepsGroupN() {
        for url in [nil, "", "about:blank", "file:///Users/me/a.html", "pesto://settings", "chrome://extensions",
                    "http://127.0.0.1:8080/page", "http://[::1]:3000/", "http://localhost:3000/", "http://printer/",
                    "https://source.example/", "https://www.example.com/", "https://app.test/", "https://x.invalid/",
                    "http://dev.localhost:8080/", "data:text/html,hi"] {
            #expect(LinkGroupNames.siteName(url: url) == nil, "\(url ?? "nil")")
            #expect(LinkGroupNames.newGroupName(sourceURL: url, otherwise: "Group 1") == "Group 1")
        }
    }
}
