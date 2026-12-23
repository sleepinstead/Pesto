import Foundation

/// The Dock's `persistent-apps` list (com.apple.dock), as Pesto reads it to tell whether the Dock keeps Pesto (Settings ▸
/// System ▸ About's Dock row). Pesto only reads the list: adding itself meant rewriting the Dock's preferences and
/// restarting the Dock, which on macOS 26 could leave a Mac with no Dock, wallpaper or ⌘Tab (bug-1962). The Dock's own
/// Options ▸ Keep in Dock is how Pesto stays in it, as with every app.
public enum DockTiles {
    /// What Settings says while the Dock doesn't keep Pesto.
    public static let keepInDockHint = "Control-click its Dock icon, then Options ▸ Keep in Dock."

    public static func bundleID(of tile: [String: Any]) -> String? {
        (tile["tile-data"] as? [String: Any])?["bundle-identifier"] as? String
    }

    public static func contains(bundleID id: String, in apps: [[String: Any]]) -> Bool {
        !id.isEmpty && apps.contains { bundleID(of: $0) == id }
    }
}
