import CoreGraphics

/// A toast goes before its time where it came from: two fingers swiped up on it, or a drag up with the button held.
public struct ToastSwipe: Sendable {
    /// How far the fingers go before the toast leaves, so resting fingers don't send it away.
    public static let dismissTravel: CGFloat = 16

    private var tracking = false
    private var across: CGFloat = 0
    private var up: CGFloat = 0

    public init() {}

    /// The fingers' own way, from a scroll event's deltas: natural scrolling (`inverted`) gives it as it is.
    public static func fingers(dx: CGFloat, dy: CGFloat, inverted: Bool) -> (right: CGFloat, up: CGFloat) {
        inverted ? (dx, -dy) : (-dx, dy)
    }

    /// Two fingers started to scroll on the toast, or the button went down on it.
    public mutating func begin() {
        tracking = true
        across = 0
        up = 0
    }

    /// One scroll or drag event. True once, when the toast should go. A scroll that began elsewhere, or its momentum,
    /// never sends it away.
    public mutating func move(right dx: CGFloat, up dy: CGFloat) -> Bool {
        guard tracking else { return false }
        across += dx
        up += dy
        guard up >= Self.dismissTravel, up > abs(across) else { return false }
        tracking = false
        return true
    }

    public mutating func end() { tracking = false }
}
