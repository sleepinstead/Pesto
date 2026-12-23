import CoreGraphics

/// A toast goes before its time where it came from: two fingers swiped down on it, or a drag down with the button held.
/// To the right, the nearest edge, does the same.
public struct ToastSwipe: Sendable {
    /// How far the fingers go before the toast leaves, so resting fingers don't send it away.
    public static let dismissTravel: CGFloat = 16

    private var tracking = false
    private var right: CGFloat = 0
    private var down: CGFloat = 0

    public init() {}

    /// The fingers' own way, from a scroll event's deltas: natural scrolling (`inverted`) gives it as it is.
    public static func fingers(dx: CGFloat, dy: CGFloat, inverted: Bool) -> (right: CGFloat, down: CGFloat) {
        inverted ? (dx, dy) : (-dx, -dy)
    }

    /// Two fingers started to scroll on the toast, or the button went down on it.
    public mutating func begin() {
        tracking = true
        right = 0
        down = 0
    }

    /// One scroll or drag event. True once, when the toast should go. A scroll that began elsewhere, or its momentum,
    /// never sends it away.
    public mutating func move(right dx: CGFloat, down dy: CGFloat) -> Bool {
        guard tracking else { return false }
        right += dx
        down += dy
        guard max(down, right) >= Self.dismissTravel, down >= 0 || right > -down, right >= 0 || down > -right else { return false }
        tracking = false
        return true
    }

    public mutating func end() { tracking = false }
}
