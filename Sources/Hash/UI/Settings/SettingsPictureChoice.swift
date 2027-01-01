import AppKit

/// A choice made by picking a picture: 72 × 46 pt pictures 14 pt apart with their names under them, the chosen one in a ring
/// of the Mac's accent colour.
@MainActor
final class SettingsPictureChoice: NSView {
    /// The picture, with 4 pt round it for the ring, and its name.
    static let cell = NSSize(width: 80, height: SettingsRowLayout.pictureCell), gap: CGFloat = 6

    var picked: (Int) -> Void = { _ in }
    var selection = 0 { didSet { for (i, c) in cells.enumerated() { c.isChosen = i == selection } } }
    var isEnabled = true { didSet { cells.forEach { $0.isEnabled = isEnabled } } }
    private var cells: [Cell] = []

    init(label: String, titles: [String], pictures: [SettingsPicture]) {
        super.init(frame: .zero)
        for (i, (title, picture)) in zip(titles, pictures).enumerated() {
            let c = Cell(title: title, picture: picture) { [weak self] in
                guard let self, self.selection != i else { return }
                self.picked(i)
            }
            c.isChosen = i == 0
            c.frame = NSRect(x: CGFloat(i) * (Self.cell.width + Self.gap), y: 0, width: Self.cell.width, height: Self.cell.height)
            cells.append(c)
            addSubview(c)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.radioGroup)
        setAccessibilityLabel(label)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize {
        NSSize(width: CGFloat(cells.count) * Self.cell.width + CGFloat(max(0, cells.count - 1)) * Self.gap, height: Self.cell.height)
    }

    private final class Cell: PressView {
        private let title: String
        private let picture: SettingsPicture
        private let action: () -> Void
        var isChosen = false { didSet { if isChosen != oldValue { needsDisplay = true } } }

        init(title: String, picture: SettingsPicture, action: @escaping () -> Void) {
            self.title = title
            self.picture = picture
            self.action = action
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }

        override func draw(_ dirtyRect: NSRect) {
            let frame = NSRect(origin: NSPoint(x: 4, y: 4), size: SettingsPictureArt.size)
            SettingsPictureArt.image(picture, dark: palette.isDark).draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            if isChosen {
                Draw.edge(frame.insetBy(dx: -4, dy: -4), corner: 11, SettingsPalette.accent, width: 2)
            } else {
                Draw.edge(frame, corner: 7, hovered ? SettingsPalette.edge : SettingsPalette.hairline)
            }
            Draw.text(title, .systemFont(ofSize: 11, weight: isChosen ? .semibold : .regular), isChosen || hovered ? SettingsPalette.title : SettingsPalette.faint,
                      in: NSRect(x: -8, y: 57, width: bounds.width + 16, height: 16), alignment: .center)
        }
        override var clipsToBounds: Bool { get { false } set {} }
        override func drawFocusRingMask() { NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 80, height: SettingsRowLayout.pictureBox), xRadius: 11, yRadius: 11).fill() }
        override func press() { action() }
        override func mouseDown(with event: NSEvent) { if isEnabled { action() } }
        override func accessibilityRole() -> NSAccessibility.Role? { .radioButton }
        override func accessibilityLabel() -> String? { title }
        override func accessibilityValue() -> Any? { isChosen ? 1 : 0 }
    }
}

/// The pictures: a window in a few flat boxes, with what the choice changes in colour.
@MainActor
enum SettingsPictureArt {
    static let size = NSSize(width: 72, height: 46)
    private struct Key: Hashable { let picture: SettingsPicture, dark: Bool }
    private static var made: [Key: NSImage] = [:]

    static func image(_ picture: SettingsPicture, dark: Bool) -> NSImage {
        let key = Key(picture: picture, dark: dark)
        if let image = made[key] { return image }
        let image = NSImage(size: size, flipped: true) { rect in
            MainActor.assumeIsolated {
                NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7).addClip()
                draw(picture, dark ? .dark : .light)
            }
            return true
        }
        made[key] = image
        return image
    }

    // MARK: Colours

    private struct Look {
        /// Behind the page, the page, a tab's name, a line on the page, and what the choice changes.
        let side, page, bar, soft, accent: NSColor
        static let dark = Look(side: NSColor(hex: "#43464C"), page: NSColor(hex: "#1B1C1E"), bar: NSColor(hex: "#6B6F77"), soft: NSColor(hex: "#33363B"), accent: NSColor(hex: "#3D94FF"))
        static let light = Look(side: NSColor(hex: "#C9CED6"), page: .white, bar: NSColor(hex: "#9CA3AE"), soft: NSColor(hex: "#E4E7EB"), accent: NSColor(hex: "#0A74FF"))
        /// The Light and Dark pictures, which look alike in either.
        static let lightTheme = Look(side: NSColor(hex: "#D5DAE1"), page: .white, bar: NSColor(hex: "#A3AAB5"), soft: NSColor(hex: "#D5DAE1"), accent: NSColor(hex: "#0A74FF"))
        static let darkTheme = Look(side: NSColor(hex: "#34373C"), page: NSColor(hex: "#17181A"), bar: NSColor(hex: "#6B6F77"), soft: NSColor(hex: "#34373C"), accent: NSColor(hex: "#3D94FF"))
    }

    // MARK: Pieces

    private static func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: NSColor, _ r: CGFloat = 0) {
        Draw.box(NSRect(x: x, y: y, width: w, height: h), corner: r, color)
    }
    private static func desktop(_ look: Look) { box(0, 0, 72, 46, look.side) }
    private static func tabs(_ color: NSColor, from y: CGFloat = 9, x: CGFloat = 5, width: CGFloat = 12, count: Int = 4) {
        for i in 0..<count { box(x, y + CGFloat(i) * 7, width, 3, color, 1.5) }
    }
    private static func lines(_ color: NSColor, x: CGFloat = 28, from y: CGFloat = 14, count: Int = 4) {
        for (i, w) in ([32, 26, 30, 18] as [CGFloat]).prefix(count).enumerated() { box(x, y + CGFloat(i) * 6, w, 3, color, 1.5) }
    }
    private static func page(_ look: Look) { box(22, 4, 46, 38, look.page, 4) }
    /// A window: its tabs at the left, its page at the right.
    private static func window(_ look: Look) {
        desktop(look)
        tabs(look.bar)
        page(look)
    }

    // MARK: Pictures

    private static func draw(_ picture: SettingsPicture, _ look: Look) {
        let accent = look.accent, white = NSColor.white
        func theme(_ look: Look) {
            window(look)
            lines(look.soft, from: 12)
        }
        func toolbar(_ height: CGFloat) {
            window(look)
            box(22, 4, 46, height, accent, 4)
            box(22, 4 + height - 3, 46, 3, accent)
            lines(look.soft, from: 4 + height + 5, count: 3)
        }
        func address(_ x: CGFloat, _ width: CGFloat) {
            window(look)
            box(x, 8, width, 5, accent, 2.5)
            lines(look.soft, from: 19, count: 3)
        }
        switch picture {
        case .themeLight: theme(.lightTheme)
        case .themeDark: theme(.darkTheme)
        case .themeAutomatic:
            theme(.lightTheme)
            NSGraphicsContext.saveGraphicsState()
            NSRect(x: 36, y: 0, width: 36, height: 46).clip()
            theme(.darkTheme)
            NSGraphicsContext.restoreGraphicsState()

        case .newTabHome:
            window(look)
            box(29, 15, 32, 7, accent, 3.5)
            for i in 0..<3 { box(31 + CGFloat(i) * 10, 28, 7, 7, look.soft, 2) }
        case .newTabCommandBar:
            window(look)
            lines(look.soft, from: 12)
            box(14, 11, 44, 24, accent, 4)
            box(19, 16, 26, 3, white, 1.5)
            box(19, 23, 34, 3, white.withAlphaComponent(0.5), 1.5)
            box(19, 29, 28, 3, white.withAlphaComponent(0.5), 1.5)
        case .newTabWebPage:
            window(look)
            box(28, 10, 34, 12, accent, 2)
            lines(look.soft, from: 26, count: 2)

        case .tabsAtTop, .tabsAtBottom:
            let top = picture == .tabsAtTop
            desktop(look)
            page(look)
            box(4, top ? 7 : 34, 14, 5, accent, 2)
            tabs(look.bar, from: top ? 16 : 8)
            lines(look.soft)

        case .addressInToolbar: address(30, 30)
        case .addressInSidebar:
            desktop(look)
            page(look)
            box(4, 7, 14, 5, accent, 2.5)
            tabs(look.bar, from: 17, count: 3)
            lines(look.soft)
        case .addressLeft: address(26, 20)
        case .addressCentered: address(35, 20)

        case .toolbarCompact: toolbar(6)
        case .toolbarRegular: toolbar(9)
        case .toolbarTall: toolbar(13)

        case .sidebarLeft, .sidebarRight:
            let left = picture == .sidebarLeft
            desktop(look)
            box(left ? 0 : 52, 0, 20, 46, accent)
            tabs(white.withAlphaComponent(0.65), x: left ? 5 : 57, width: 10)
            box(left ? 24 : 4, 4, 44, 38, look.page, 4)
            lines(look.soft, x: left ? 30 : 10)

        case .panesInARow:
            desktop(look)
            for i in 0..<4 { box(4 + CGFloat(i) * 16.5, 5, 14.5, 36, i == 0 ? accent : look.page, 3) }
        case .panesInAGrid:
            desktop(look)
            for i in 0..<4 { box(4 + CGFloat(i % 2) * 33, 5 + CGFloat(i / 2) * 19, 31, 17, i == 0 ? accent : look.page, 3) }

        case .playerSimple:
            desktop(look)
            box(8, 15, 56, 16, look.page, 4)
            box(14, 21, 22, 4, look.bar, 2)
            box(44, 20, 6, 6, accent, 3)
            box(54, 20, 6, 6, look.bar, 3)
        case .playerArtwork:
            desktop(look)
            box(8, 8, 56, 30, look.page, 4)
            box(12, 12, 14, 14, accent, 3)
            box(30, 13, 26, 4, look.bar, 2)
            box(30, 20, 18, 3, look.soft, 1.5)
            box(12, 31, 48, 3, look.soft, 1.5)
            box(12, 31, 20, 3, accent, 1.5)
        }
    }
}
