/// Whether the click that brings Hash forward from behind another app also reaches the page under it (AppKit's
/// `acceptsFirstMouse`, asked of the page's view when its window isn't key).
///
/// Arc's doesn't: measured on Arc 1.174.3 (30 Nov 2026) with Finder in front, one click on a link in an Arc page
/// brought Arc forward and the page heard nothing (no pointerdown, mousedown, mouseup or click, no navigation); the
/// next click opened the link. Hash's page view said yes, because Chromium's does while a DevTools session is attached,
/// and every Hash page has one: a click meant to bring Hash forward pressed a link or a button (bug-947).
///
/// macOS makes Hash active before AppKit hands it that click, so "is Hash active" alone can't tell it apart: the click
/// that brought Hash forward is the one made no later than the moment Hash became active (`activatedAt`, both on the
/// system's uptime clock, as NSEvent.timestamp is). Inside Hash (another Hash window in front, or the sidebar focused
/// and the page in its docked window) Chromium's own answer stands, so a click on the page right after one on the
/// sidebar still reaches it.
public enum PageFirstClick {
    /// A click this soon after Hash became active still counts as the one that brought it forward: the window server
    /// stamps the click, then activates Hash, and AppKit hands the click over after.
    public static let activationSlack = 0.05

    /// Whether a click is the one that brought Hash forward from behind another app: Hash isn't active yet, or the click
    /// was made no later than the moment it became active. A sidebar row ignores it, as Arc's do (bug-1015): measured on
    /// Arc 1.17x (offline copy, real clicks, 30 Nov 2026) with Finder in front, a click on a sidebar tab brought Arc
    /// forward and left the open tab as it was, 6 times out of 6; the next click switched.
    public static func broughtHashForward(hashIsActive: Bool, clickedAt: Double, activatedAt: Double?) -> Bool {
        guard hashIsActive else { return true }
        if let activatedAt, clickedAt <= activatedAt + activationSlack { return true }
        return false
    }

    /// Settings ▸ Tabs ▸ "Switch tabs from behind other apps" (`AppSettings.switchTabsFromBehind`, bug-1015), Hash's own and
    /// off by default: the click on a sidebar row that brings Hash forward opens the row too. A row that doesn't take the
    /// first mouse only hears that click when macOS made Hash active before handing it over, so on, the row takes it.
    public static func sidebarRowTakesFirstMouse(switchFromBehind: Bool) -> Bool {
        sidebarRowTakesFirstMouse(switchFromBehind: switchFromBehind, broughtHashForward: true)
    }

    /// Whether a sidebar row or favorite takes the click on a browser window that isn't key. A click inside Hash, while a
    /// Peek, a Little Window or another of its windows has the keys, is an ordinary one and opens the row, as in Arc,
    /// where the rows stay in reach of a Peek (bug-242). Answering no to it, the first click only made the window key
    /// (bug-1124). The click that brings Hash forward takes it only with "Switch tabs from behind other apps" on (bug-1015).
    public static func sidebarRowTakesFirstMouse(switchFromBehind: Bool, broughtHashForward: Bool) -> Bool {
        switchFromBehind || !broughtHashForward
    }

    /// Whether a sidebar row acts on a click: always while Hash was already in front; the click that brought it forward
    /// only with "Switch tabs from behind other apps" on (bug-1015), otherwise only Arc's coming forward.
    public static func sidebarRowTakesClick(broughtHashForward: Bool, switchFromBehind: Bool) -> Bool {
        !broughtHashForward || switchFromBehind
    }

    /// A click on the floating sidebar (the sidebar slid out over a hidden one) while another app is in front (bug-1070). Its
    /// panel never makes Hash active on its own, so that click switched the tab and left the other app in front, with the
    /// setting off and on. It goes as on the docked sidebar: Hash comes forward, and the row opens only with "Switch tabs
    /// from behind other apps" on. With Hash in front it is an ordinary click.
    public static func floatingSidebarClick(hashIsActive: Bool, switchFromBehind: Bool) -> (bringsHashForward: Bool, rowTakesClick: Bool) {
        hashIsActive ? (false, true) : (true, switchFromBehind)
    }

    /// `clickedAt`: the click's time (nil when asked without an event). `activatedAt`: when Hash last became active.
    public static func reachesPage(hashIsActive: Bool, clickedAt: Double?, activatedAt: Double?, chromiumAnswer: Bool) -> Bool {
        guard hashIsActive else { return false }
        if let clickedAt, let activatedAt, clickedAt <= activatedAt + activationSlack { return false }
        return chromiumAnswer
    }
}
