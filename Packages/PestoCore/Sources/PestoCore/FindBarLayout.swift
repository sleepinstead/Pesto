import CoreGraphics

/// Find in page: a card with a dialog's corners, a line of its own round it and a shadow under it. The field's text, the
/// arrows and the ✕ stand centred on its height. The field says "Find in page..." while empty. With words in it the
/// trailing end says what they found: "3 of 12" and the arrows when the page has them, "Not found" in place of both when
/// it hasn't, and nothing while the field is empty or the page hasn't answered yet. ↑ and ↓ on the keyboard step through
/// the matches as the arrows do and leave the caret where it is (bug-1812).
public enum FindBarLayout {
    public static let size = CGSize(width: 340, height: 44)
    public static let corner: CGFloat = 14
    /// From the leading edge to the glyph, and from the glyph to the field's text.
    public static let leading: CGFloat = 14
    public static let glyphGap: CGFloat = 10
    /// The empty field's text.
    public static let placeholder = "Find in page..."
    /// What stands in for the count and the arrows when the page has none of the words.
    public static let notFound = "Not found"
    /// Each button's square, which takes its clicks, and the room between two and after the last.
    public static let side: CGFloat = 28
    public static let gap: CGFloat = 6
    public static let trailingInset: CGFloat = 8
    /// From the count's last digit, or "Not found"'s last letter, to the next button's square.
    public static let textGap: CGFloat = 10

    /// What the bar shows after the field.
    public enum Trailing: Equatable {
        /// An empty field, or a page that hasn't answered: only the ✕.
        case nothing
        /// The page has none of the words: "Not found", no arrows.
        case notFound
        /// "active of count" and the arrows.
        case matches(String)

        public var showsArrows: Bool {
            if case .matches = self { return true }
            return false
        }
    }

    public static func trailing(query: String, matches: Int?, active: Int) -> Trailing {
        guard !query.isEmpty, let matches else { return .nothing }
        return matches == 0 ? .notFound : .matches("\(max(1, min(active, matches))) of \(matches)")
    }

    /// A key the field doesn't type: ↑ and ↓ step back and forward through the matches, as the arrows; any other
    /// key is the field's own (nil). `forward` is what the step does.
    public enum Key { case up, down, other }

    public static func step(for key: Key) -> Bool? {
        switch key {
        case .up: false
        case .down: true
        case .other: nil
        }
    }

    /// The buttons' squares in a bar `size`: the ✕, then, when `arrows`, ↓ and ↑ before it.
    public static func buttonFrames(in size: CGSize, arrows: Bool) -> (close: CGRect, down: CGRect?, up: CGRect?) {
        let close = CGRect(x: size.width - trailingInset - side, y: ((size.height - side) / 2).rounded(), width: side, height: side)
        guard arrows else { return (close, nil, nil) }
        return (close, close.offsetBy(dx: -side - gap, dy: 0), close.offsetBy(dx: -2 * (side + gap), dy: 0))
    }

    /// Where the text after the field (count or "Not found") ends.
    public static func textTrailingEdge(in size: CGSize, arrows: Bool) -> CGFloat {
        let f = buttonFrames(in: size, arrows: arrows)
        return (f.up ?? f.close).minX - textGap
    }
}
