import AppKit
import PestoEngine

/// A page Pesto draws itself (an Easel or a note) instead of a website. It keeps its own address and hands
/// external links to Chromium.
@MainActor
protocol NativePage: AnyObject {
    func owns(_ url: String) -> Bool
}

@MainActor
enum PageEngines {
    /// The app's pages of its own (EaselBrowser), registered at launch: a browser for an address
    /// one of them owns, else nil.
    static var nativePage: ((_ frame: NSRect, _ url: String, _ delegate: PestoBrowserDelegate?, _ incognito: Bool, _ profilePath: String?) -> PestoBrowser?)?
    /// Whether `nativePage` would make the page for this address (an easel's), without making it.
    static var isNativePage: ((_ url: String) -> Bool)?

    static func makeBrowser(frame: NSRect, url: String?, delegate: PestoBrowserDelegate?, incognito: Bool,
                            profilePath: String?, history: PageHistory? = nil,
                            duplicating source: PestoBrowser? = nil) -> PestoBrowser {
        // An easel's address (Arc's Easels): its canvas, not a page.
        if let url, let page = nativePage?(frame, url, delegate, incognito, profilePath) { return page }
        let restored = url.flatMap { u in history.flatMap { !incognito && $0.restores(into: .chromium, at: u) ? $0 : nil } }
        if let url, let source {
            return PestoBrowser(frame: frame, url: url, delegate: delegate, incognito: incognito,
                              profilePath: profilePath, duplicating: source)
        }
        guard let url, let restored else {
            return PestoBrowser(frame: frame, url: url, delegate: delegate, incognito: incognito, profilePath: profilePath)
        }
        return PestoBrowser(frame: frame, url: url, delegate: delegate, incognito: incognito, profilePath: profilePath,
                          history: ["history": restored.state.base64EncodedString(), "index": restored.index])
    }

    /// Whether a tab at `url` can take a spare page (SparePage), and the saved history it then gets,
    /// as makeBrowser would hand it in.
    static func spareFill(url: String, incognito: Bool, history: PageHistory?) -> (canTake: Bool, history: [String: Any]?) {
        guard SparePage.canTake(isEasel: isNativePage?(url) ?? false, incognito: incognito) else { return (false, nil) }
        let restored = history.flatMap { $0.restores(into: .chromium, at: url) ? $0 : nil }
        return (true, restored.map { ["history": $0.state.base64EncodedString(), "index": $0.index] })
    }

    /// Whether `browser` is one of the engines' pages (not an easel): only those have a history to save.
    static func savesHistory(_ browser: PestoBrowser) -> Bool { !(browser is NativePage) }

    static func leavesCanvas(_ browser: PestoBrowser, for url: String) -> Bool {
        guard let canvas = browser as? NativePage else { return false }
        return !canvas.owns(url)
    }
}
