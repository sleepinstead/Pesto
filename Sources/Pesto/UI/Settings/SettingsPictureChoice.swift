import AppKit

/// A choice made by picking a picture, as Dia's Tab layout is: 68 × 43 pt pictures 24 pt apart with their names under them,
/// the chosen one in a ring.
@MainActor
final class SettingsPictureChoice: NSView {
    static let cell = NSSize(width: 76, height: 72), gap: CGFloat = 16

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

    private final class Cell: SettingsPressView {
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
            let frame = NSRect(x: 4, y: 4, width: SettingsPictureArt.size.width, height: SettingsPictureArt.size.height)
            SettingsPictureArt.image(picture).draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            if isChosen {
                let ring = NSBezierPath(roundedRect: frame.insetBy(dx: -2.5, dy: -2.5), xRadius: 8, yRadius: 8)
                ring.lineWidth = 3
                NSColor.controlAccentColor.setStroke()
                ring.stroke()
            }
            let font = NSFont.systemFont(ofSize: 11, weight: isChosen ? .bold : .regular)
            let color: NSColor = isChosen || hovered ? .labelColor : .secondaryLabelColor
            let text = NSAttributedString(string: title, attributes: [.font: font, .foregroundColor: color])
            let width = text.size().width
            text.draw(at: NSPoint(x: (bounds.width - width) / 2, y: 57.5))
        }
        override var clipsToBounds: Bool { get { false } set {} }
        override func drawFocusRingMask() { NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 76, height: 51), xRadius: 9, yRadius: 9).fill() }
        override func press() { action() }
        override func mouseDown(with event: NSEvent) { if isEnabled { action() } }
        override func accessibilityRole() -> NSAccessibility.Role? { .radioButton }
        override func accessibilityLabel() -> String? { title }
        override func accessibilityValue() -> Any? { isChosen ? 1 : 0 }
    }
}

/// The pictures: the corner of a window over a blue desktop, with what the choice changes in the accent's blue.
@MainActor
enum SettingsPictureArt {
    static let size = NSSize(width: 68, height: 43)
    private static var made: [SettingsPicture: NSImage] = [:]

    static func image(_ picture: SettingsPicture) -> NSImage {
        if let image = made[picture] { return image }
        let image = NSImage(size: size, flipped: true) { rect in
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).addClip()
            desktop()
            draw(picture)
            // A hairline: a white page ran into the white row in Light mode.
            NSColor(white: 0.5, alpha: 0.35).setStroke()
            NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 5.5, yRadius: 5.5).stroke()
            return true
        }
        made[picture] = image
        return image
    }

    // MARK: Colours

    nonisolated private static func rgb(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    @MainActor private struct Look {
        let chrome, page, row, icon, line, faint: NSColor
        static let light = Look(chrome: rgb(0xDBE2EA), page: .white, row: .white, icon: rgb(0x141414), line: rgb(0xE0E0E0), faint: rgb(0xCDCDCD))
        static let dark = Look(chrome: rgb(0x3B3D41), page: rgb(0x1D1D1F), row: rgb(0x5B5D62), icon: .white, line: rgb(0x8E9095), faint: rgb(0x6A6C71))
    }
    private static let blue = rgb(0x3478F6)

    // MARK: Pieces

    private static func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r).fill()
    }
    private static func dot(_ x: CGFloat, _ y: CGFloat, _ d: CGFloat, _ color: NSColor) { box(x - d / 2, y - d / 2, d, d, d / 2, color) }

    private static func desktop() {
        rgb(0x1540D2).setFill()
        NSRect(origin: .zero, size: size).fill()
        NSGradient(colors: [rgb(0x46A6EA), rgb(0x3F8FE0), rgb(0x1540D2)], atLocations: [0, 0.35, 1], colorSpace: .sRGB)?
            .draw(fromCenter: NSPoint(x: 22, y: 0), radius: 0, toCenter: NSPoint(x: 22, y: 0), radius: 56, options: [])
    }
    private static func lights(_ x: CGFloat, _ y: CGFloat) {
        for (i, c) in [0xEC4038, 0xF6C945, 0x5BC75A].enumerated() { dot(x + CGFloat(i) * 5.8, y, 3.5, rgb(c)) }
    }
    /// A tab's row: its icon and its name.
    private static func tab(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, icon: NSColor, line: NSColor) {
        box(x - 1.85, y - 1.85, 3.7, 3.7, 1.3, icon)
        box(x + 4.1, y - 1.2, w, 2.4, 0.4, line)
    }

    /// Dia's Sidebar picture: a window with its sidebar at the left, a tab chosen, the page at the right.
    private static func sidebarWindow(_ look: Look, tabs: Bool = true) {
        box(2.9, 3.9, 90, 60, 5, look.chrome)
        box(46.5, 7.25, 60, 60, 3, look.page)
        lights(9.9, 11.6)
        guard tabs else { return }
        box(6.25, 19.9, 37.2, 8, 2.2, look.row)
        tab(10.25, 23.9, 20.8, icon: look.icon, line: look.line)
        tab(10.25, 34.4, 20.8, icon: look.faint, line: look.faint)
        tab(10.25, 41.9, 20.8, icon: look.faint, line: look.faint)
    }

    /// A window with a toolbar `height` tall over the page.
    private static func toolbarWindow(_ height: CGFloat) {
        box(2.9, 3.9, 90, 60, 5, Look.light.chrome)
        Look.light.page.setFill()
        NSRect(x: 2.9, y: 3.9 + height, width: 90, height: 60).fill()
        box(9, 3.9 + height + 5, 26, 2.4, 0.4, Look.light.line)
        box(9, 3.9 + height + 10, 50, 2.4, 0.4, Look.light.line)
        box(9, 3.9 + height + 15, 44, 2.4, 0.4, Look.light.line)
    }

    /// The page of a window with only a strip of its sidebar in the picture.
    private static func newTabWindow() {
        box(2.9, 3.9, 90, 60, 5, Look.light.chrome)
        box(6.4, 7.25, 90, 60, 3, Look.light.page)
    }

    // MARK: Pictures

    private static func draw(_ picture: SettingsPicture) {
        let look = Look.light
        switch picture {
        case .themeLight: sidebarWindow(.light)
        case .themeDark: sidebarWindow(.dark)
        case .themeAutomatic:
            sidebarWindow(.light)
            NSGraphicsContext.saveGraphicsState()
            let half = NSBezierPath()
            half.move(to: NSPoint(x: 42, y: 0))
            half.line(to: NSPoint(x: 68, y: 0))
            half.line(to: NSPoint(x: 68, y: 43))
            half.line(to: NSPoint(x: 26, y: 43))
            half.close()
            half.addClip()
            desktop()
            sidebarWindow(.dark)
            NSGraphicsContext.restoreGraphicsState()

        case .newTabHome:
            newTabWindow()
            box(33, 12, 8, 6.5, 2, look.line)
            box(17, 21, 40, 13, 3.5, blue)
            box(21, 24, 14, 2, 0.4, .white.withAlphaComponent(0.85))
            dot(52.5, 30, 3.6, .white)
        case .newTabCommandBar:
            newTabWindow()
            box(12, 12, 28, 2.4, 0.4, look.line)
            box(12, 36, 44, 2.4, 0.4, look.line)
            box(16, 14.5, 42, 21, 3.5, rgb(0x2B2C2F))
            box(18, 21, 38, 6, 1.6, blue)
            box(20, 17, 12, 1.8, 0.4, .white.withAlphaComponent(0.9))
            box(20, 23.1, 18, 1.8, 0.4, .white)
            box(20, 30, 22, 1.8, 0.4, .white.withAlphaComponent(0.45))
        case .newTabWebPage:
            newTabWindow()
            box(6.4, 7.25, 90, 5.5, 3, look.line)
            box(6.4, 10.25, 90, 2.5, 0, look.line)
            box(12, 17, 20, 15, 2, blue)
            for (i, w) in [24, 18, 22].enumerated() { box(36, 18 + CGFloat(i) * 5, CGFloat(w), 2.4, 0.4, look.faint) }
            box(12, 36, 46, 2.4, 0.4, look.line)

        case .tabsAtTop, .tabsAtBottom:
            sidebarWindow(.light, tabs: false)
            let ys: [CGFloat] = picture == .tabsAtTop ? [21.5, 30, 37.5] : [36, 19.5, 27]
            box(6.25, ys[0] - 4, 37.2, 8, 2.2, blue)
            tab(10.25, ys[0], 20.8, icon: .white, line: .white.withAlphaComponent(0.8))
            for y in ys.dropFirst() { tab(10.25, y, 20.8, icon: look.faint, line: look.faint) }

        case .addressInToolbar, .addressInSidebar:
            sidebarWindow(.light, tabs: false)
            let inSidebar = picture == .addressInSidebar
            box(24, 7.25, 90, 60, 3, inSidebar ? .white : look.chrome)
            box(2.9, 12, 21, 40, 0, look.chrome)
            for (i, c) in [0xEC4038, 0xF6C945, 0x5BC75A].enumerated() { dot(8 + CGFloat(i) * 4.6, 10.6, 3, rgb(c)) }
            if inSidebar {
                box(5.4, 16, 16.2, 6.6, 2, blue)
                box(7.8, 18.5, 9, 1.7, 0.4, .white)
            } else {
                box(26.5, 16.4, 60, 60, 3, .white)
                box(26.5, 7.4, 33, 6.6, 2, blue)
                box(29, 9.9, 16, 1.7, 0.4, .white)
            }
            for y in (inSidebar ? [28, 34.5, 41] : [19, 25.5, 32, 38.5]) as [CGFloat] {
                box(6, y - 1.5, 3, 3, 1, look.faint)
                box(11, y - 1, 9, 2, 0.4, look.faint)
            }

        case .addressLeft, .addressCentered:
            toolbarWindow(16)
            for i in 0..<2 { dot(9.5 + CGFloat(i) * 6, 11.9, 3, look.faint) }
            box(picture == .addressLeft ? 20.5 : 26, 8.4, picture == .addressLeft ? 30 : 24, 7, 2.2, blue)
            box(picture == .addressLeft ? 23.5 : 31.5, 11, 13, 1.8, 0.4, .white)
            if picture == .addressCentered { dot(62, 11.9, 3, look.faint) } else { dot(62, 11.9, 3, look.faint) }

        case .toolbarCompact, .toolbarRegular, .toolbarTall:
            let h: CGFloat = picture == .toolbarCompact ? 8 : picture == .toolbarRegular ? 12.5 : 17
            toolbarWindow(h)
            lights(9.5, 3.9 + h / 2)
            box(28, 3.9 + h / 2 - h * 0.28, 30, h * 0.56, min(2.4, h * 0.2), blue)

        case .sidebarLeft: sidebarWindow(.light)
        case .sidebarRight:
            // The window's other top corner: its sidebar is on that side.
            box(-25, 3.9, 90.1, 60, 5, look.chrome)
            box(-20, 7.25, 41.5, 60, 3, look.page)
            box(24.6, 11, 37.2, 8, 2.2, look.row)
            tab(28.6, 15, 20.8, icon: look.icon, line: look.line)
            for y in [25.5, 33, 40.5] as [CGFloat] { tab(28.6, y, 20.8, icon: look.faint, line: look.faint) }

        case .panesInARow, .panesInAGrid:
            box(4, 4, 60, 35, 4, look.chrome)
            if picture == .panesInARow {
                for i in 0..<4 { box(6 + CGFloat(i) * 14.25, 6, 13.25, 31, 2, i == 0 ? blue : .white) }
            } else {
                for i in 0..<4 { box(6 + CGFloat(i % 2) * 28.5, 6 + CGFloat(i / 2) * 16, 27.5, 15, 2, i == 0 ? blue : .white) }
            }

        case .playerSimple, .playerArtwork:
            look.chrome.setFill()
            NSRect(origin: .zero, size: size).fill()
            tab(8, 6, 26, icon: look.faint, line: look.faint)
            box(56, 0, 40, 60, 0, .white)
            if picture == .playerSimple {
                box(4, 22, 48, 16, 3.5, .white)
                box(9, 25.5, 24, 2.2, 0.4, look.line)
                for (i, x) in [18, 28, 38].enumerated() { dot(CGFloat(x), 33, i == 1 ? 4.6 : 3, i == 1 ? blue : look.faint) }
            } else {
                box(4, 15, 48, 23, 3.5, .white)
                box(7, 18, 12, 12, 2, blue)
                box(22, 19.5, 22, 2.2, 0.4, look.icon.withAlphaComponent(0.75))
                box(22, 24.5, 15, 2.2, 0.4, look.faint)
                box(7, 33.5, 42, 1.6, 0.8, look.line)
                box(7, 33.5, 18, 1.6, 0.8, blue)
            }
        }
    }
}
