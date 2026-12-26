import Foundation

/// How the Add button moves: its + turns under the pointer, stands as a × while the menu is open, and it gives under a press.
public enum AddButtonMotion {
    public static let response = 0.28
    public static let pressedScale = 0.94

    /// The +'s turn, in degrees.
    public static func turn(hovered: Bool, open: Bool) -> Double { open ? 135 : hovered ? 90 : 0 }
}
