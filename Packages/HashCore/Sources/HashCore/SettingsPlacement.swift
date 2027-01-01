import CoreGraphics

/// Settings' window: Dia's size, which doesn't change, and where it comes up.
public enum SettingsPlacement {
    public static let size = CGSize(width: 780, height: 600)
    public static let listWidth: CGFloat = 196

    /// Where it was left, if all of it is still on `screen`, the part of the browser window's screen that windows may use. Else
    /// over the middle of the browser window, or of the screen without one, and never past the screen's edges.
    public static func origin(left: CGRect?, browser: CGRect?, screen: CGRect) -> CGPoint {
        if let left, screen.contains(left) { return left.origin }
        let middle = browser ?? screen
        func fit(_ at: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat { max(low, min(at, high)).rounded() }
        return CGPoint(x: fit(middle.midX - size.width / 2, screen.minX, screen.maxX - size.width),
                       // A screen too low for it keeps its title bar in reach.
                       y: min(fit(middle.midY - size.height / 2, screen.minY, screen.maxY - size.height), screen.maxY - size.height))
    }
}

/// The pages down Settings' left side, under the traffic lights and the search, with Chromium Settings after them. Pages that
/// belong together stand together, as in Dia.
public struct SettingsList: Equatable, Sendable {
    public static let rowHeight: CGFloat = 30
    public static let groupGap: CGFloat = 14
    public static let top: CGFloat = 92

    private let count: Int
    private let groups: [Int]

    /// `groups`: the rows a new group starts with.
    public init(count: Int, groups: [Int] = []) {
        self.count = count
        self.groups = groups
    }

    public func y(_ index: Int) -> CGFloat { Self.top + CGFloat(index) * Self.rowHeight + CGFloat(groups.filter { $0 <= index }.count) * Self.groupGap }
    /// Chromium Settings, a group of its own.
    public var last: CGFloat { y(count) + Self.groupGap }
}

/// What a key or a command does while Settings is the window in front.
public enum SettingsCommands {
    public enum Escape: Equatable, Sendable { case endEditing, clearSearch, close }

    /// Esc undoes the last thing opened: a field being typed in, then the search, then Settings.
    public static func escape(typing: Bool, searching: Bool) -> Escape {
        typing ? .endEditing : searching ? .clearSearch : .close
    }

    /// Commands that change how Hash looks or runs, or open a window of their own: Settings stays in front.
    private static let elsewhere: Set<String> = [
        "settings", "toolbarSettings", "sidebarSettings", "quickActions", "essentialShortcuts", "closeTab", "closeWindow", "toggleSidebar", "toggleToolbar", "focusMode",
        "appearanceAutomatic", "appearanceLight", "appearanceDark", "toggleDarkWebsites", "pauseAllMedia", "stayOnTop", "checkForUpdates", "setDefaultBrowser",
        "copyAppInfo", "revealData", "newWindow", "newBlankWindow", "newIncognitoWindow", "newLittleWindow", "closeLittleWindows", "manageProfiles",
    ]

    /// Whether a command acts on the page or the sidebar: the browser window comes in front for it.
    public static func actsOnBrowser(_ action: String) -> Bool { own(action) == nil && !elsewhere.contains(action) }

    /// The page's commands that Settings has too: from the menu bar or a key of one's own they act on it while it is in front.
    public enum Own: Equatable, Sendable { case find, back, forward }
    public static func own(_ action: String) -> Own? {
        switch action {
        case "find": return .find
        case "goBack": return .back
        case "goForward": return .forward
        default: return nil
        }
    }
}
