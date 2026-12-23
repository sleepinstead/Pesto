import Foundation

/// Settings ▸ Advanced "When opening Pesto, start on a new tab" (X DM 7 Nov 2026, not in Arc, which
/// always opens on the tab in use last). On, the window in front opens with no tab selected and
/// the command bar ready for a new one, as ⌘T makes it; the sidebar keeps every tab.
public enum LaunchStart {
    /// Why this process started.
    public enum Launch: Equatable, Sendable {
        /// The user opened Pesto: the Dock, Finder, Spotlight, a login item, Restart to Update.
        case opened
        /// To open a link or file from another app: its tab is what the window shows.
        case forLink
        /// First launch: onboarding comes first.
        case firstRun
        /// A site installed as an app was opened while Pesto was quit, and its launcher started Pesto to run it (bug-2072).
        case forWebApp
    }

    /// Whether the browser windows come up as the launch ends. Not for a web app's launch: Safari's and Chrome's web
    /// apps open only the app's window, and Pesto's windows wait, hidden, until Pesto itself is asked for (its Dock icon,
    /// ⌘⇥, a link that opens in Pesto).
    public static func showsBrowserWindows(_ launch: Launch) -> Bool { launch != .forWebApp }

    public static func startsOnNewTab(enabled: Bool, launch: Launch) -> Bool {
        enabled && launch == .opened
    }

    /// The order matters: a first run that came with a link still runs onboarding.
    /// `launch(firstRun:withLinks:)`, then a web app's launch (WebAppLaunch.startedByLauncher): a link
    /// that came with it still shows its tab.
    public static func launch(firstRun: Bool, withLinks: Bool, byWebApp: Bool) -> Launch {
        let other = launch(firstRun: firstRun, withLinks: withLinks)
        return byWebApp && other == .opened ? .forWebApp : other
    }

    public static func launch(firstRun: Bool, withLinks: Bool) -> Launch {
        if firstRun { return .firstRun }
        if withLinks { return .forLink }
        return .opened
    }
}
