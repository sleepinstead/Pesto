import CoreGraphics
import Foundation

/// When a tab dragged over the page opens room for itself. A pointer that rushes past the page's edges on its way to another
/// one opens nothing there: the panes would swing about after it. The room opens once it slows down.
public struct SplitDropIntent: Sendable {
    /// Points a second.
    public static let rushing = 900.0
    /// How far back the speed is measured.
    static let window = 0.06

    private var samples: [(time: Double, point: CGPoint)] = []

    public init() {}

    /// Whether the drag, now at `point`, may change what it shows.
    public mutating func settles(at point: CGPoint, time: Double) -> Bool {
        samples = samples.filter { time - $0.time <= Self.window } + [(time, point)]
        guard let first = samples.first, time > first.time else { return false }
        return hypot(point.x - first.point.x, point.y - first.point.y) / (time - first.time) < Self.rushing
    }
}
