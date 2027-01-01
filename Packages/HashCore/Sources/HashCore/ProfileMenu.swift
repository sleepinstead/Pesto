import Foundation

/// The sidebar's profile switcher, at its bottom left: every profile with the open one ticked, then the way to make one
/// and to look after them. The menu bar's Profiles menu has the same rows.
public enum ProfileMenu {
    public enum Row: Equatable, Sendable {
        /// `shortcut` is the command whose keys show at the row's end, for the first nine.
        case profile(id: UUID?, name: String, isOpen: Bool, shortcut: String?)
        case separator
        case command(action: String, title: String, symbol: String)
    }

    /// The command that opens profile `position` (from 1), nil past the ninth.
    public static func shortcut(position: Int) -> String? { (1...9).contains(position) ? "profile\(position)" : nil }

    /// `profiles` is every profile in order, Default (nil) first.
    public static func rows(profiles: [(id: UUID?, name: String)], open: UUID?) -> [Row] {
        profiles.enumerated().map { i, p in
            .profile(id: p.id, name: p.name, isOpen: p.id == open, shortcut: shortcut(position: i + 1))
        } + [.separator,
             .command(action: "newProfile", title: "New Profile…", symbol: "plus"),
             .command(action: "manageProfiles", title: "Manage Profiles", symbol: "gearshape")]
    }

    /// The letter in a profile's round badge: the name's first letter or digit, in capitals.
    public static func letter(_ name: String) -> String {
        name.first { $0.isLetter || $0.isNumber }.map { String($0).uppercased() } ?? "•"
    }
}
