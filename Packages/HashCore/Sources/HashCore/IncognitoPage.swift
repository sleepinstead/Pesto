import CoreGraphics
import Foundation

/// What an incognito window's empty card shows: one line, and under it the home page's search box. Whoever has ⌘T open the
/// command bar gets the line alone: the bar is their search. Nothing on it moves.
public enum IncognitoPage {
    public static let line = "Hash forgets this window when you close it."

    /// Whether the card shows the line: an incognito window with no tab, or a lone tab with no page. In a split the empty
    /// pane stays blank under its bar, as the home page leaves it.
    public static func shows(incognito: Bool, panes: Int, noTab: Bool, emptyTab: Bool, inSplit: Bool) -> Bool {
        incognito && (noTab ? panes == 0 : panes == 1 && emptyTab && !inSplit)
    }

    /// Whether the search box is under it: only for those whose new tab is the home page.
    public static func showsSearch(opens: NewTabOpens) -> Bool { opens == .homePage }

    /// Whether a new window opens its search at once. Not an incognito one without the box: it opens on the line, and
    /// typing, Return, a click or ⌘T brings the command bar.
    public static func newWindowSearches(incognito: Bool, opens: NewTabOpens) -> Bool { !incognito || showsSearch(opens: opens) }

    /// How much of #121212 lies over the window's black, so the card stands a shade off the sidebar.
    public static let cardInk = 0.9

    public static let lineSize: CGFloat = 16, lineHeight: CGFloat = 22
    static let aboveBox: CGFloat = 28

    /// The line in a card `w`×`h` (top-left origin): over the home page's box where there is one, else a little above the middle.
    public static func lineFrame(cardWidth w: CGFloat, cardHeight h: CGFloat, search: Bool) -> CGRect {
        let top = search ? RiseLayout.barTop(cardHeight: h) - aboveBox - lineHeight : max(0, ((h - lineHeight) * 0.47).rounded())
        return CGRect(x: 0, y: top, width: w, height: lineHeight)
    }
}
