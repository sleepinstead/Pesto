import CoreGraphics

/// Where a toast rests: 10 pt in from the page's top right corner, where the find bar goes too, so under the toolbar and
/// beside a sidebar at the window's right. Frames are AppKit's (y up), in window coordinates.
public enum ToastPlacement {
    public static let inset: CGFloat = 10

    /// The widest a toast gets in `window`: it starts no nearer than `inset` to the left edge, and a long text ends in "…".
    public static func limit(page: CGRect, window: CGRect) -> CGFloat {
        min(ToastLayout.maxWidth, min(page.maxX, window.maxX) - window.minX - 2 * inset)
    }

    public static func frame(size: CGSize, page: CGRect, window: CGRect) -> CGRect {
        CGRect(x: min(page.maxX, window.maxX) - inset - size.width, y: max(window.minY + inset, min(page.maxY, window.maxY) - inset - size.height),
               width: size.width, height: size.height)
    }

    /// The part of `page` a toast may cover: under a toolbar that floats over it, and under its bars or the find bar
    /// (`findBar`: how far that reaches down, 0 while it is away), which share the page's top.
    public static func clear(page: CGRect, toolbar: CGFloat = 0, infoBars: CGFloat = 0, findBar: CGFloat = 0) -> CGRect {
        var page = page
        page.size.height = max(0, page.height - max(infoBars, toolbar + findBar))
        return page
    }

    /// How far above its place a toast starts, and where it goes: past the window's top edge, its shadow's line too.
    public static func travel(from rest: CGRect, window: CGRect) -> CGFloat { window.maxY - rest.minY + 4 }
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
