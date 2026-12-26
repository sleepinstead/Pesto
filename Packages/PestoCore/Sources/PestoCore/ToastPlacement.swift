import CoreGraphics

/// Where a toast rests: in the middle of the page's top edge, half over the toolbar above it. Frames are AppKit's (y up), in
/// window coordinates.
public enum ToastPlacement {
    /// The least room between a toast and the window's or the page's edge.
    public static let inset: CGFloat = 10
    /// How far a toast hangs into the page; the rest of it is over the toolbar.
    static let hang: CGFloat = 15

    /// What of the page the window shows, left to right: a page beside a side panel runs past the window's edge.
    private static func span(_ page: CGRect, _ window: CGRect) -> (left: CGFloat, right: CGFloat) {
        let left = max(page.minX, window.minX)
        return (left, max(left, min(page.maxX, window.maxX)))
    }

    /// The widest a toast gets: the page's own width, and a long text ends in "…".
    public static func limit(page: CGRect, window: CGRect) -> CGFloat {
        let (left, right) = span(page, window)
        return min(ToastLayout.maxWidth, right - left - 2 * inset)
    }

    public static func frame(size: CGSize, page: CGRect, window: CGRect) -> CGRect {
        let (left, right) = span(page, window)
        // With no toolbar over the page, all of it hangs in the page.
        let bottom = min(page.maxY - hang, window.maxY - inset - size.height)
        return CGRect(x: ((left + right - size.width) / 2).rounded(), y: max(window.minY + inset, bottom), width: size.width, height: size.height)
    }

    /// The part of `page` under a toolbar that floats over it.
    public static func clear(page: CGRect, toolbar: CGFloat) -> CGRect {
        var page = page
        page.size.height = max(0, page.height - toolbar)
        return page
    }

    /// How far above its place a toast starts, and where it goes: past the window's top edge, its shadow's line too.
    public static func travel(from rest: CGRect, window: CGRect) -> CGFloat { window.maxY - rest.minY + 4 }
}

/// A toast's parts, left to right on one 38 pt row: its picture, words, the quieter part after them, a key, and its buttons.
public struct ToastLayout: Equatable, Sendable {
    public static let height: CGFloat = 38
    public static let corner: CGFloat = 13
    public static let maxWidth: CGFloat = 520
    public static let picture = CGRect(x: 0, y: 0, width: height, height: height)
    static let quietGap: CGFloat = 5
    static let gap: CGFloat = 12
    static let buttonGap: CGFloat = 2

    public private(set) var width: CGFloat
    public private(set) var text = CGRect.zero
    public private(set) var after = CGRect.zero
    public private(set) var key = CGRect.zero
    public private(set) var buttons: [CGRect] = []

    /// From the parts' own widths (0 for one it doesn't have). Wider than `limit`, the quieter part gives up its width first,
    /// then the words.
    public init(text textWidth: CGFloat, after afterWidth: CGFloat = 0, key keyWidth: CGFloat = 0, buttons buttonWidths: [CGFloat] = [],
                limit: CGFloat = maxWidth) {
        func lay(_ words: [CGFloat]) -> CGFloat {
            var x = Self.picture.maxX
            func place(_ width: CGFloat, _ height: CGFloat, gap: CGFloat) -> CGRect {
                guard width > 0 else { return .zero }
                defer { x += gap + width }
                return CGRect(x: x + gap, y: (Self.height - height) / 2, width: width, height: height)
            }
            text = place(words[0], 18, gap: 0)
            after = place(words[1], 18, gap: Self.quietGap)
            key = place(keyWidth, 18, gap: Self.gap)
            buttons = buttonWidths.enumerated().map { place($1, ButtonSize.toast.height, gap: $0 == 0 ? Self.gap : Self.buttonGap) }
            return x + (buttonWidths.isEmpty ? 14 : 6)
        }
        width = 0
        let whole = lay([textWidth, afterWidth])
        width = whole
        guard whole > limit else { return }
        let offAfter = min(afterWidth, whole - limit)
        width = lay([textWidth - min(textWidth, whole - limit - offAfter), afterWidth - offAfter])
    }

    /// On its way here from `old`, `way` of it done: the card's width and where its parts are. A part `old` doesn't have is in
    /// its place at once, and each has its own width, so no word is cut on its way.
    public func moving(from old: ToastLayout, _ way: Double) -> ToastLayout {
        func move(_ part: CGRect, _ from: CGRect) -> CGRect {
            part.width > 0 && from.width > 0 ? part.offsetBy(dx: (from.minX - part.minX) * (1 - way), dy: 0) : part
        }
        var row = self
        row.width += (old.width - width) * (1 - way)
        (row.text, row.after, row.key) = (move(text, old.text), move(after, old.after), move(key, old.key))
        row.buttons = buttons.enumerated().map { old.buttons.indices.contains($0) ? move($1, old.buttons[$0]) : $1 }
        return row
    }
}
