import Foundation

/// The menu bar's Pesto menu between About Pesto and Hide Pesto, row for row as Arc's (read over
/// Accessibility, Arc 1.170):
///
///     About Arc
///     ──
///     Settings…, Share Arc, Set as Default Browser
///     ──
///     Import from Another Browser…, Check for Updates…, Services ▸
///
/// Pesto has no Share Pesto row. Rows are key-action identifiers, so the command bar finds each one too. Pesto adds Clear
/// Browsing Data… (Chrome's row) and keeps Import from Arc or Dia… where Arc has
/// Import from Another Browser…. Services ▸ ends the second section, as in Arc 1.178.2 (bug-2205): it is AppKit's
/// Services menu, and macOS sends Services and Shortcuts-app keyboard shortcuts to an app only through one.
public enum AppMenu {
    public static let sections: [[String]] = [
        ["settings", "setDefaultBrowser", "clearBrowsingData"],
        ["importData", "checkForUpdates"],
    ]
    /// The section Services ▸ ends.
    public static let servicesAfterSection = 1
    public static let servicesTitle = "Services"
}
