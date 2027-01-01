import CoreGraphics

/// One of the buttons on screen that open the same panel (Search, Downloads, Extensions).
public struct PanelButton: Equatable, Sendable {
    /// Its left edge in the window.
    public var x: CGFloat
    /// The sidebar's own, which its panel hangs from first (Downloads).
    public var comesFirst: Bool
    /// The click under way is on it.
    public var pressed: Bool

    public init(x: CGFloat, comesFirst: Bool = false, pressed: Bool = false) {
        self.x = x
        self.comesFirst = comesFirst
        self.pressed = pressed
    }

    /// The one the panel hangs from: the one pressed; without a press the one that comes first (for a panel that opens by itself), else the one furthest right.
    public static func pick(_ all: [PanelButton]) -> Int? {
        if let pressed = all.firstIndex(where: \.pressed) { return pressed }
        return all.indices.max { a, b in
            all[a].comesFirst != all[b].comesFirst ? all[b].comesFirst : all[a].x < all[b].x
        }
    }
}
