import CoreGraphics
import Foundation

/// Picked tabs dragged in the sidebar float as one stack with their count, as in Arc and Dia. The rows stay in place under
/// Arc's insertion line (SidebarDragStill).
public enum SidebarDragStack {
    /// Up to this many picked items show one card behind the row and are named one by one; more show two and are counted.
    public static let foldAfter = 4

    static func folds(_ count: Int) -> Bool { count > foldAfter }

    /// A drag of several items floats them as one stack with their count, as Arc and Dia show a drag of picked tabs:
    /// the row in front, one card behind it, two once the items fold (`folds`), each `stackStep` further right
    /// and down, and the count in a badge on the row's top right corner, `badgeOut` past it. In points, y down, from the
    /// floating row's top left: `frame` is the whole picture around the row, `cards` the cards behind it, back first.
    public struct Stack: Equatable, Sendable {
        public var frame: CGRect
        public var cards: [CGRect]
        public var badge: CGRect

        public init(frame: CGRect, cards: [CGRect], badge: CGRect) {
            self.frame = frame; self.cards = cards; self.badge = badge
        }
    }

    public static let stackStep: CGFloat = 4
    public static let badgeHeight: CGFloat = 18
    public static let badgeOut: CGFloat = 6

    /// The stack of `count` items around a floating row `row` big, its count's digits `label` wide. A badge is round
    /// for one digit and grows for more. nil for one item, which floats its row alone.
    public static func stack(row: CGSize, count: Int, label: CGFloat) -> Stack? {
        guard count > 1 else { return nil }
        let front = CGRect(origin: .zero, size: row)
        let cards = (1...(folds(count) ? 2 : 1)).reversed().map { k in
            front.offsetBy(dx: CGFloat(k) * stackStep, dy: CGFloat(k) * stackStep)
        }
        let width = max(badgeHeight, label.rounded(.up) + 10)
        let badge = CGRect(x: row.width + badgeOut - width, y: -badgeOut, width: width, height: badgeHeight)
        return Stack(frame: cards.reduce(front.union(badge)) { $0.union($1) }, cards: cards, badge: badge)
    }

    /// The words a stack's row shows in its title's place, for the picked items' titles in list order, the order they
    /// land in: up to `foldAfter` it names each, "B, C, D"; once they fold it names the first and counts the rest,
    /// "B and 11 more", as a pull request's card counts the failing checks it leaves out. nil for one item, which shows
    /// its own title.
    public static func stackTitle(_ titles: [String]) -> String? {
        guard titles.count > 1 else { return nil }
        guard folds(titles.count) else { return titles.joined(separator: ", ") }
        return "\(titles[0]) and \(titles.count - 1) more"
    }
}
