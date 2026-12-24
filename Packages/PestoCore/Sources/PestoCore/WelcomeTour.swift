import Foundation

/// The pages a new Pesto opens on: a pinned folder of tabs that show what the browser does, as Arc's first space has.
/// They are files in the app (`resources/welcome`), so they need no connection.
public enum WelcomeTour {
    public struct Page: Equatable, Sendable {
        public let name: String
        public let title: String
        /// The SF Symbol its tab has for an icon, also before the page is first opened.
        public let symbol: String
        var file: String { name + ".html" }
    }

    public static let folderName = "Welcome to Pesto"
    public static let pages = [Page(name: "index", title: "Welcome to Pesto", symbol: "hand.wave.fill"),
                               Page(name: "spaces", title: "Spaces", symbol: "square.stack.fill"),
                               Page(name: "command-bar", title: "Command bar", symbol: "command"),
                               Page(name: "split-view", title: "Split view", symbol: "rectangle.split.2x1.fill"),
                               Page(name: "privacy", title: "Privacy", symbol: "hand.raised.fill")]
    static let shown = ChromePageAddress.pestoPrefix + "welcome"

    public static func address(_ page: Page, resources: URL? = Bundle.main.resourceURL) -> String {
        (resources ?? URL(fileURLWithPath: "/")).appendingPathComponent("welcome/" + page.file).absoluteURL.absoluteString
    }

    /// The page at `url`, in this Pesto or in one that stood elsewhere.
    public static func page(at url: String) -> Page? {
        guard url.hasPrefix("file:"), let path = URL(string: url)?.pathComponents.suffix(4), path.count == 4,
              Array(path.prefix(3)) == ["Contents", "Resources", "welcome"] else { return nil }
        return pages.first { $0.file == path.last }
    }

    /// `pesto://welcome/spaces`: how a page's address reads, rather than where the app keeps it.
    static func display(_ url: String) -> String? {
        page(at: url).map { $0 == pages[0] ? shown : shown + "/" + $0.name }
    }

    /// The page typed that way.
    static func typed(_ text: String) -> String? {
        var text = text.lowercased()
        if text.hasSuffix("/") { text.removeLast() }
        return pages.first { text == shown + "/" + $0.name || (text == shown && $0 == pages[0]) }.map { address($0) }
    }

    /// Pesto was moved since its tabs were saved (out of Downloads, or macOS ran it from a copy the first time): the tabs
    /// of `items` on a page of the tour, at its new place.
    public static func moved(_ items: [SidebarItem], resources: URL? = Bundle.main.resourceURL) -> [SidebarItem] {
        items.compactMap { item in
            guard var tab = item.tab else { return nil }
            func now(_ url: String) -> String { page(at: url).map { address($0, resources: resources) } ?? url }
            (tab.url, tab.savedURL) = (now(tab.url), now(tab.savedURL))
            guard tab != item.tab else { return nil }
            var moved = item
            moved.data = .tab(tab)
            return moved
        }
    }

    /// The tab a link from `tab` to another page of the tour goes to: that page's own, beside it in the folder. nil opens
    /// the link where it was clicked.
    public static func tab(for link: String, clickedIn tab: SidebarItem, siblings: [SidebarItem]) -> UUID? {
        guard let from = tab.tab, page(at: from.url) != nil, let to = page(at: link) else { return nil }
        return siblings.first { $0.id != tab.id && ($0.tab.map { page(at: $0.url) == to } ?? false) }?.id
    }
}
