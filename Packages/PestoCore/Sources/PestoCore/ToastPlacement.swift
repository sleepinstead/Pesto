import CoreGraphics

/// Where a toast rests: 20 pt in from the right and the bottom of the window. A sidebar at the window's right keeps its
/// place, and the toast sits beside it, over the page. Frames are AppKit's (y up), in window coordinates.
public enum ToastPlacement {
    public static let inset: CGFloat = 20
    /// How far below its place a toast starts, and where it goes: past the window's bottom edge.
    public static let travel: CGFloat = 80
    /// More than this between the page and the window's right edge is a sidebar, not the page's margin.
    static let sidebar: CGFloat = 60

    /// The widest a toast gets in `window`: it starts no nearer than `inset` to the left edge, and a long text ends in "…".
    public static func limit(page: CGRect, window: CGRect) -> CGFloat {
        min(ToastLayout.maxWidth, right(page, window) - window.minX - 2 * inset)
    }

    public static func frame(size: CGSize, page: CGRect, window: CGRect) -> CGRect {
        CGRect(x: right(page, window) - inset - size.width, y: window.minY + inset, width: size.width, height: size.height)
    }

    private static func right(_ page: CGRect, _ window: CGRect) -> CGFloat {
        window.maxX - page.maxX > sidebar ? page.maxX : window.maxX
    }
}

/// A toast's parts, left to right on one 44 pt row: its tile, words, a key's cap and the words after it, a chevron when
/// the whole toast opens something, and its buttons.
public struct ToastLayout: Equatable, Sendable {
    public static let height: CGFloat = 44
    public static let corner: CGFloat = 14
    public static let maxWidth: CGFloat = 520
    public static let tile: CGFloat = 28
    public static let chevron: CGFloat = 16
    static let pad: CGFloat = 8
    static let gap: CGFloat = 10
    static let buttonGap: CGFloat = 4

    public private(set) var width: CGFloat
    public private(set) var text = CGRect.zero
    public private(set) var cap = CGRect.zero
    public private(set) var after = CGRect.zero
    public private(set) var chevron = CGRect.zero
    public private(set) var buttons: [CGRect] = []

    public static let tileFrame = CGRect(x: pad, y: (height - tile) / 2, width: tile, height: tile)

    /// From the parts' own widths (0 for one it doesn't have). Wider than `limit`, the words after the cap give up their
    /// width first, then the words before it.
    public init(text textWidth: CGFloat, cap capWidth: CGFloat = 0, after afterWidth: CGFloat = 0, opens: Bool = false,
                buttons buttonWidths: [CGFloat] = [], limit: CGFloat = maxWidth) {
        func lay(_ words: [CGFloat]) -> CGFloat {
            var x = Self.tileFrame.maxX
            func place(_ width: CGFloat, _ height: CGFloat, gap: CGFloat = Self.gap) -> CGRect {
                guard width > 0 else { return .zero }
                defer { x += gap + width }
                return CGRect(x: x + gap, y: (Self.height - height) / 2, width: width, height: height)
            }
            text = place(words[0], 18)
            cap = place(capWidth, 24)
            after = place(words[1], 18)
            chevron = opens ? place(Self.chevron, Self.chevron, gap: 6) : .zero
            buttons = buttonWidths.enumerated().map { place($1, ButtonSize.medium.height, gap: $0 == 0 ? Self.gap + 4 : Self.buttonGap) }
            return x + (buttonWidths.isEmpty ? opens ? 10 : 16 : Self.pad)
        }
        width = 0
        let whole = lay([textWidth, afterWidth])
        width = whole
        guard whole > limit else { return }
        let offAfter = min(afterWidth, whole - limit)
        width = lay([textWidth - min(textWidth, whole - limit - offAfter), afterWidth - offAfter])
    }
}
