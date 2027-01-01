import Foundation

/// The menu of the sidebar's empty part, its top bar and its bottom row.
public enum SpaceMenuLayout {
    public enum Item: Equatable, Sendable { case newFolder, profile, color, searchEngine, manageProfiles, customize }

    /// The menu's groups, a separator between two. An incognito or Blank Window stays on its own tabs, so neither changes its
    /// profile here. An incognito window's profile isn't in Settings, so its search engine is picked here (bug-413).
    public static func sections(incognito: Bool = false, blank: Bool = false) -> [[Item]] {
        let own: [Item] = incognito ? [.color, .searchEngine] : blank ? [.color, .manageProfiles] : [.profile, .color]
        return [[.newFolder], own, [.customize]]
    }
}
