import Foundation

/// Whether this is Pesto's first launch, which opens on the welcome instead of a browser window.
public enum FirstLaunch {
    /// The settings of a data folder that has none yet. `AppSettings()` says the welcome was seen, which is right for a
    /// settings.json from before it was kept there and wrong for a new install (bug-2261).
    public static func settings() -> AppSettings {
        var s = AppSettings()
        s.hasSeenImportPrompt = false
        return s
    }

    /// Shown until it was gone through once, and never to someone whose sidebar already has tabs.
    public static func showsWelcome(_ settings: AppSettings, tabs: Int) -> Bool { !settings.hasSeenImportPrompt && tabs <= 2 }

    /// A link from another app while the welcome is up waits for its end: there is no browser window yet, and one brought up
    /// for the link stood there with its commands off (bug-2262). Pesto's own `pesto:` links go through.
    public static func holds(link: String, welcoming: Bool) -> Bool {
        welcoming && URL(string: link)?.scheme?.lowercased() != "pesto"
    }
}
