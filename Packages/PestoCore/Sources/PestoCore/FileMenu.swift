import Foundation

/// The menu bar's File menu, row for row as Arc 1.172.1 has it (read over Accessibility and
/// captured with and without a tab selected, 9 Nov 2026, bug-279). Rows are key-action
/// identifiers; a separator goes between sections.
///
///     New Tab…, New Window, Blank Window, New Incognito Window, New Little Arc Window,
///     Restore Last Closed Tab
///     ──
///     Open Command Bar
///     ──
///     New Profile, New Note
///     ──
///     Close Window, Close Tab (only while a tab is selected)
///     ──
///     Share…, Capture…, Capture Full Page, Capture in Portrait Mode, Save Page As, Print
///
/// Pesto adds Install Page as App… after Save Page As (bug-470; the owner asked for it in the menu, 4 Dec 2026).
/// Arc had no such row; Chrome keeps it beside Save Page As in its "Cast, save and share" menu.
///
/// New Note is Dia's (1.62), with the notes already written in a Notes menu under it.
///
/// Arc also carries Archive Tab and Send to Dia as hidden rows; they never show, so
/// Pesto leaves them out. Arc keeps New Space… in the Spaces menu and New Folder… in Tabs.
public enum FileMenu {
    public static let sections: [[String]] = [
        ["newTab", "newWindow", "newBlankWindow", "newIncognitoWindow", "newLittleWindow", "reopenClosedTab"],
        ["editURL"],
        ["newProfile", "newNote"],
        ["closeWindow", "closeTab"],
        ["share", "capturePage", "captureFullPage", "capturePortrait", "savePageAs", "installApp", "print"],
    ]

    /// Whether a row shows. Arc hides Close Tab while no tab is selected (its window shows the
    /// command bar over an empty page); ⌘W still closes the window then.
    public static func shows(_ id: String, tabSelected: Bool) -> Bool {
        id == "closeTab" ? tabSelected : true
    }

    /// What ⌘W (Close Tab, Arc's "Close current tab or window") closes.
    public enum CloseTarget: String, Equatable, Sendable {
        case commandBar, tab, window, nothing
    }

    /// What ⌘W closes, what is in front first. With a tab selected the command bar goes as Escape does
    /// and the tab stays (bug-497); then the tab. A window with no tab closes as a whole, the bar over it or
    /// not, as Arc's new windows do at once (bug-644): Close Tab is hidden there, so ⌘W is the window's. On the home
    /// page the bar is the page's own search field (`barInPage`), part of the tab, so the tab goes at once.
    /// With no window on screen nothing does: the tabs of the closed one wait for it to open again (bug-2323).
    public static func closeTab(commandBarOpen: Bool, tabSelected: Bool, barInPage: Bool = false, windowShown: Bool = true) -> CloseTarget {
        guard windowShown else { return .nothing }
        guard tabSelected else { return .window }
        return commandBarOpen && !barInPage ? .commandBar : .tab
    }

    /// The rows that show, in sections, as the menu draws them.
    public static func shown(tabSelected: Bool) -> [[String]] {
        sections.map { $0.filter { shows($0, tabSelected: tabSelected) } }.filter { !$0.isEmpty }
    }
}
