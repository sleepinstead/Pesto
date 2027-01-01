import Foundation

/// The Little Window's "Open in" menu (its ⌄ and ⇧⌘O): one row per space.
public enum LittleMoveMenu {
    /// The ⌄ opens the menu only when there is another space to pick.
    public static func showsChevron(spaces: Int) -> Bool { spaces > 1 }

    /// The rows: the space "Open in" names first, then the rest in sidebar order.
    public static func order<ID: Equatable>(_ spaces: [ID], target: ID) -> [ID] {
        spaces.filter { $0 == target } + spaces.filter { $0 != target }
    }
}
