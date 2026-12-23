import AppKit

/// A borderless button that runs a closure: SwiftUI's `Button { } label: { Image(…) }` with
/// `.buttonStyle(.plain)`, or a small push button with a title.
final class ClosureButton: NSButton {
    var onPress: () -> Void

    /// A plain glyph: no bezel, no hover, the symbol in `tint`.
    init(symbol: String, size: CGFloat, weight: NSFont.Weight = .regular, tint: NSColor = .labelColor, onPress: @escaping () -> Void) {
        self.onPress = onPress
        super.init(frame: .zero)
        isBordered = false
        imagePosition = .imageOnly
        image = SidebarSymbols.image(symbol, size: size, weight: weight)
        contentTintColor = tint
        setButtonType(.momentaryChange)
        target = self
        action = #selector(fire)
        sizeToFit()
    }

    /// A push button with a title.
    init(title: String, controlSize: NSControl.ControlSize = .regular, onPress: @escaping () -> Void) {
        self.onPress = onPress
        super.init(frame: .zero)
        self.title = title
        bezelStyle = .push
        self.controlSize = controlSize
        font = .systemFont(ofSize: NSFont.systemFontSize(for: controlSize))
        target = self
        action = #selector(fire)
        sizeToFit()
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func fire() { onPress() }
}

/// The shadow of a FindBarCard drawn in the browser window, with none under the card (CardShadow).
final class CardShadowLayer: CALayer {
    private let around = CAShapeLayer()

    override init() {
        super.init()
        shadowColor = NSColor.black.cgColor
        shadowRadius = CardShadow.radius
        shadowOffset = CGSize(width: 0, height: -CardShadow.drop)
        shadowOpacity = 0
        around.fillRule = .evenOdd
        mask = around
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    /// It follows its card at once, as the card moves.
    override func action(forKey event: String) -> CAAction? { nil }

    var shows: Bool {
        get { shadowOpacity > 0 }
        set { shadowOpacity = newValue ? CardShadow.opacity : 0 }
    }

    func fit(_ card: CGRect, cornerRadius: CGFloat) {
        frame = card
        shadowPath = CGPath(roundedRect: bounds, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        around.frame = bounds
        around.path = CardShadow.mask(card: bounds, cornerRadius: cornerRadius)
    }

}

/// The find bar's card, in the command bar's colour. Solid: a material blends only with its own window, and the bar's is
/// empty, so over a white page the card was a pale grey with white text on it.
final class FindBarCard: NSView {
    init(radius: CGFloat) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = radius
        layer?.cornerCurve = .continuous
    }

    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let c = FindBarLayout.ground(dark: dark)
        layer?.backgroundColor = NSColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: 1).cgColor
    }
}

extension NSView {
    /// DevTools (and a page) are Chromium child windows of the main window. After a click in one,
    /// AppKit treated the next click on the main window as the one that activates it, and a toolbar
    /// button needed a second click (bug-42), even once AppKit itself already had the main window
    /// key. Chrome draws all of it in one window, so buttons take that click while focus is in this
    /// window or its children; a click into an inactive Pesto still only activates it, and one that
    /// takes focus from an extension's popup only closes the popup (bug-87). See FirstClick.
    var takesClickFromChildWindow: Bool {
        guard let window, let key = NSApp.keyWindow else { return false }
        return FirstClick.takes(appActive: NSApp.isActive, focusInWindow: key === window || key.parent === window,
                                closedPopup: ExtensionPopupWindow.closed(by: NSApp.currentEvent))
    }

    /// The part of the view that can be on screen: its visible rect cut to every view it sits in.
    /// Since macOS 14 a view doesn't clip what it holds unless it says so (`clipsToBounds`), and
    /// AppKit's `visibleRect`, which a tracking area `.inVisibleRect` covers, isn't cut by such a
    /// view. The sidebar's spaces sit side by side on a strip, so the next space's list and tiles lay
    /// under the page with tracking areas there, and a pointer resting on the page hovered one of
    /// its tabs and showed the tab's name (bug-527).
    var shownRect: NSRect {
        var r = visibleRect
        var next = superview
        while let s = next, !r.isEmpty {
            r = r.intersection(convert(s.bounds, from: s))
            next = s.superview
        }
        return r
    }

    /// Whether a pointer event's spot is on the shown part of the view (`shownRect`).
    func shows(_ event: NSEvent) -> Bool {
        event.window === window && shownRect.contains(convert(event.locationInWindow, from: nil))
    }
}
