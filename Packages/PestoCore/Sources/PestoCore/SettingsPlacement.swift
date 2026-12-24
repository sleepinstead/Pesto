import CoreGraphics

/// Where Settings' card stands in the browser window it opens over: in the middle, Dia's 780 × 600 where there is room and as
/// big as the window lets it be where there isn't.
public struct SettingsPlacement: Equatable, Sendable {
    public static let size = CGSize(width: 780, height: 600)
    /// Clear room between the card and the window's edges.
    public static let margin: CGFloat = 24
    /// Narrower than this the list is icons alone, with the search beside the page's name.
    public static let fullListFrom: CGFloat = 700
    public static let fullList: CGFloat = 196

    public let card: CGRect
    public let compact: Bool

    public init(window: CGSize) {
        let width = min(Self.size.width, max(0, window.width - 2 * Self.margin))
        let height = min(Self.size.height, max(0, window.height - 2 * Self.margin))
        card = CGRect(x: ((window.width - width) / 2).rounded(), y: ((window.height - height) / 2).rounded(), width: width, height: height)
        compact = width < Self.fullListFrom
    }

    public var listWidth: CGFloat { compact ? 54 : Self.fullList }
}

/// The pages down Settings' left side, from the card's top, with Chromium Settings under a line at the foot. In a card too low
/// for all of them the rows stand closer, so the last page is always there. Pages that belong together stand together, as in Dia.
public struct SettingsList: Equatable, Sendable {
    public static let rowHeight: CGFloat = 28
    private static let gap: CGFloat = 2, groupGap: CGFloat = 10

    private let top, step: CGFloat
    /// The rows a new group starts with, where there is room for the space before them.
    private let groups: [Int]
    /// Where Chromium Settings starts, and the line over it.
    public let foot, line: CGFloat

    public init(height: CGFloat, compact: Bool, count: Int, groups: [Int] = []) {
        top = compact ? 12 : 96
        foot = height - 12 - Self.rowHeight
        line = foot - 10
        step = min(Self.rowHeight + Self.gap, max(0, (line - 9 + Self.gap - top) / CGFloat(max(count, 1))).rounded(.down))
        self.groups = top + CGFloat(count) * step + CGFloat(groups.count) * Self.groupGap <= line - 9 + Self.gap ? groups : []
    }

    /// In the lowest windows the rows touch, so a name still fits.
    public func row(_ index: Int) -> (y: CGFloat, height: CGFloat) { (top + CGFloat(index) * step + CGFloat(groups.filter { $0 <= index }.count) * Self.groupGap, step < 20 ? step : step - Self.gap) }
}

/// Settings is a card over the browser window, so what a key or a command does depends on what the card has on it.
public enum SettingsOverlay {
    public enum Escape: Equatable, Sendable { case endEditing, clearSearch, close }

    /// Esc undoes the last thing opened: a field being typed in, then the search, then Settings.
    public static func escape(typing: Bool, searching: Bool) -> Escape {
        typing ? .endEditing : searching ? .clearSearch : .close
    }

    /// Commands that leave Settings up: they change how Pesto looks or runs, or open a window of their own. Any other acts on
    /// the page or the sidebar under the card, so the card goes first.
    private static let stays: Set<String> = [
        "settings", "toolbarSettings", "quickActions", "essentialShortcuts", "closeTab", "closeWindow", "toggleSidebar", "toggleToolbar", "focusMode",
        "appearanceAutomatic", "appearanceLight", "appearanceDark", "toggleDarkWebsites", "pauseAllMedia", "stayOnTop", "checkForUpdates", "setDefaultBrowser",
        "copyAppInfo", "revealData", "newWindow", "newBlankWindow", "newIncognitoWindow", "newLittleWindow", "closeLittleWindows",
    ]

    public static func closes(for action: String) -> Bool { command(for: action) == nil && !stays.contains(action) }

    /// The page's commands that Settings has too: from the menu bar or a key of one's own they act on it while it is up.
    public enum Command: Equatable, Sendable { case find, back, forward }
    public static func command(for action: String) -> Command? {
        switch action {
        case "find": return .find
        case "goBack": return .back
        case "goForward": return .forward
        default: return nil
        }
    }
}
