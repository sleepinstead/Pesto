import Foundation

/// The Little Window's extensions menu, under the puzzle piece (bug-1157).
public enum LittleExtensionsMenu {
    /// The puzzle piece shows only while the page's profile has an extension to list.
    public static func showsButton(extensions: Int) -> Bool { extensions > 0 }

    /// By name, case aside.
    public static func order<T>(_ items: [T], name: (T) -> String) -> [T] { DeveloperExtensionsList.order(items, name: name) }
}

/// What the left of a Little Window's address pill shows (Arc's URLField.Accessory, bug-1157): the profile indicator
/// once there is a profile besides Default, else the open padlock on a page that isn't served over https, else the
/// magnifier. The profile indicator takes the slot the padlock would have, and the padlock then goes in the label,
/// before the address (URLField.shouldShowInsecureIconInLabel).
public enum LittleAddressAccessory: Equatable, Sendable {
    case profileIndicator
    case search
    case insecureIcon

    public static func pick(showsProfile: Bool, insecure: Bool) -> LittleAddressAccessory {
        showsProfile ? .profileIndicator : insecure ? .insecureIcon : .search
    }

    /// The padlock in the label, before the address: an insecure page whose slot the profile indicator holds.
    public static func padlockInLabel(showsProfile: Bool, insecure: Bool) -> Bool { showsProfile && insecure }
}
