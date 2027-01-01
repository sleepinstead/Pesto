import HashCore
import Testing

struct SiteLinksTests {
    @Test func helpIsLocal() {
        let links = HelpMenuLinks.all
        #expect(links.first?.title == "Hash Help")
        #expect(links.compactMap(\.url).allSatisfy { $0.hasPrefix("file:") || $0.hasPrefix("chrome://") })
        #expect(links.filter { $0.url == nil }.map(\.title) == ["Release Notes"])
    }
}
