import Foundation
import HashCore
import Testing

struct WelcomeTourTests {
    let here = URL(fileURLWithPath: "/Applications/Hash.app/Contents/Resources", isDirectory: true)
    let before = URL(fileURLWithPath: "/private/var/folders/x/AppTranslocation/1/d/Hash.app/Contents/Resources", isDirectory: true)

    private func tab(_ url: String, parent: UUID = UUID()) -> SidebarItem { SidebarItem.tab(url, title: "", parent: parent) }

    @Test func everyPageIsInTheApp() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../resources")
        #expect(WelcomeTour.pages.count == 5)
        for page in WelcomeTour.pages {
            let url = try #require(URL(string: WelcomeTour.address(page, resources: root)))
            let html = try String(contentsOf: url, encoding: .utf8)
            #expect(html.contains("<title>\(page.title)</title>"), "a tab reads the same before its page loads")
            #expect(html.contains("default-src 'none'"), "no page of the tour can reach the internet")
            #expect(!html.contains("http://") && !html.contains("https://"))
            for part in html.matches(of: #/(?:href|src)="([^"#]+)"/#).map({ String($0.output.1) }) where !part.hasPrefix("../PRIVACY") {
                #expect(FileManager.default.fileExists(atPath: url.deletingLastPathComponent().appendingPathComponent(part).path), "\(page.name): \(part)")
            }
        }
    }

    @Test func addressesReadAsHashPages() {
        let profiles = WelcomeTour.address(WelcomeTour.pages[1], resources: here)
        #expect(profiles == "file:///Applications/Hash.app/Contents/Resources/welcome/profiles.html")
        #expect(ChromePageAddress.display(profiles) == "hash://welcome/profiles")
        #expect(ChromePageAddress.display(WelcomeTour.address(WelcomeTour.pages[0], resources: here)) == "hash://welcome")
        #expect(TypedURL.fromInput("hash://welcome/profiles") == WelcomeTour.address(WelcomeTour.pages[1]))
        #expect(TypedURL.fromInput("hash://welcome/") == WelcomeTour.address(WelcomeTour.pages[0]))
        #expect(TypedURL.fromInput("hash://welcome/other") == "chrome://welcome/other")
        for other in ["file:///Users/me/welcome/profiles.html", "https://example.com/Contents/Resources/welcome/profiles.html"] {
            #expect(ChromePageAddress.display(other) == other)
        }
    }

    @Test func everyTabHasAnIconBeforeItsPageLoads() {
        let icons = WelcomeTour.pages.map { tab(WelcomeTour.address($0, resources: here)).tab?.iconKey.flatMap(NativeAddress.symbol(iconKey:)) }
        #expect(icons == WelcomeTour.pages.map(\.symbol))
        #expect(!NativeAddress.isNative(WelcomeTour.address(WelcomeTour.pages[0], resources: here)), "it is a page with an address all the same")
    }

    @Test func tabsFollowTheAppToItsNewPlace() {
        let page = WelcomeTour.pages[2], away = tab("https://example.com/")
        var left = tab(WelcomeTour.address(page, resources: before))
        var data = left.tab!
        data.url = "https://example.org/"
        left.data = .tab(data)
        let moved = WelcomeTour.moved([away, left, tab(WelcomeTour.address(page, resources: here))], resources: here)
        #expect(moved.map(\.id) == [left.id])
        #expect(moved.first?.tab?.url == "https://example.org/", "the page a tab was left on stays")
        #expect(moved.first?.tab?.savedURL == WelcomeTour.address(page, resources: here))
    }

    @Test func aLinkGoesToThePagesOwnTab() {
        let tabs = WelcomeTour.pages.map { tab(WelcomeTour.address($0, resources: here)) }
        let profiles = WelcomeTour.address(WelcomeTour.pages[1], resources: here)
        #expect(WelcomeTour.tab(for: profiles, clickedIn: tabs[0], siblings: tabs) == tabs[1].id)
        #expect(WelcomeTour.tab(for: profiles, clickedIn: tabs[0], siblings: [tabs[0]]) == nil, "its tab was closed")
        #expect(WelcomeTour.tab(for: "https://example.com/", clickedIn: tabs[0], siblings: tabs) == nil)
        #expect(WelcomeTour.tab(for: profiles, clickedIn: tab("https://example.com/"), siblings: tabs) == nil)
    }
}
