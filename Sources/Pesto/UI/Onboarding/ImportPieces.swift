import AppKit
import SwiftUI

// The pieces the import and the first launch are drawn from, in Settings' boxes and colours.

/// One of the window's pages: what it shows is read again in `refresh`, which follows the model.
class ImportPageView: NSView {
    let model: ImportFlowModel
    init(model: ImportFlowModel) {
        self.model = model
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    func refresh() {}
}

/// Settings' label with words that change: a plain `stringValue` would drop its line height and its place on the line.
final class ImportLabel: NSTextField {
    private var look: [NSAttributedString.Key: Any] = [:]
    var text = "" { didSet { if text != oldValue { write() } } }
    var color = NSColor.labelColor {
        didSet {
            guard color != oldValue else { return }
            look[.foregroundColor] = color
            write()
        }
    }

    convenience init(_ text: String, _ size: CGFloat, _ line: CGFloat, _ weight: NSFont.Weight, _ color: NSColor, lines: Int = 1, centred: Bool = false) {
        self.init(labelWithString: "")
        if lines != 1 {
            cell?.wraps = true
            maximumNumberOfLines = lines
        }
        look = settingsLook(size, line, weight, color, lines: lines)
        look[.font] = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        if centred, let style = (look[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle {
            style.alignment = .center
            look[.paragraphStyle] = style
        }
        self.color = color
        self.text = text
        write()
    }
    private func write() { attributedStringValue = NSAttributedString(string: text, attributes: look) }
}

/// Equal buttons side by side.
final class ImportButtons: NSView {
    struct Button {
        var title: String
        var key = ""
        var kind = ButtonKind.grey
        var enabled = true
        let action: () -> Void
    }
    static let height: CGFloat = 36, gap: CGFloat = 10
    private var made: [(key: String, kind: ButtonKind, view: FlatButton)] = []

    override var isFlipped: Bool { true }

    func show(_ buttons: [Button]) {
        if made.map(\.key) != buttons.map(\.key) || made.map(\.kind) != buttons.map(\.kind) {
            made.forEach { $0.view.removeFromSuperview() }
            made = buttons.map { ($0.key, $0.kind, FlatButton($0.title, key: $0.key, kind: $0.kind, size: .large, action: $0.action)) }
            made.forEach { addSubview($0.view) }
            needsLayout = true
        }
        for (button, view) in zip(buttons, made.map(\.view)) {
            view.title = button.title
            view.isEnabled = button.enabled
            view.action = button.action
        }
    }

    override func layout() {
        super.layout()
        let count = CGFloat(max(1, made.count)), width = (bounds.width - Self.gap * (count - 1)) / count
        for (i, b) in made.enumerated() { b.view.frame = NSRect(x: CGFloat(i) * (width + Self.gap), y: 0, width: width, height: Self.height) }
    }
}

/// A box of rows with a line between them, which scrolls where it has more than fit.
final class ImportBox: SettingsLayerView {
    private let scroll = NSScrollView()
    private let document = FlippedView()
    let rows: [NSView]
    private let rowHeight: CGFloat

    init(_ rows: [NSView], rowHeight: CGFloat) {
        self.rows = rows
        self.rowHeight = rowHeight
        super.init(fill: SettingsPalette.card, corner: SettingsMetrics.cardCorner, edge: SettingsPalette.hairline)
        layer?.masksToBounds = true
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.verticalScrollElasticity = .none
        scroll.automaticallyAdjustsContentInsets = false
        scroll.documentView = document
        addSubview(scroll)
        for (i, row) in rows.enumerated() {
            if i > 0 { document.addSubview(SettingsLayerView(fill: SettingsPalette.hairline)) }
            document.addSubview(row)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    var fullHeight: CGFloat { CGFloat(rows.count) * rowHeight }

    override func layout() {
        super.layout()
        scroll.frame = bounds
        document.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(bounds.height, fullHeight))
        var y: CGFloat = 0
        for view in document.subviews {
            if rows.contains(where: { $0 === view }) {
                view.frame = NSRect(x: 0, y: y, width: bounds.width, height: rowHeight)
                y += rowHeight
            } else {
                view.frame = NSRect(x: 0, y: y, width: bounds.width, height: 1)
            }
        }
    }
}

/// A tile, a name with or without a line under it, a value and a control.
final class ImportRowView: NSView {
    private let tile: SettingsTileView
    private let title: NSTextField
    private let sub = ImportLabel("", 12, 16, .regular, SettingsPalette.faint)
    private let value = ImportLabel("", 13, 18, .regular, SettingsPalette.faint)
    let control: NSView

    init(symbol: String, color: SettingsRow.Tile.Color, title: String, control: NSView) {
        tile = SettingsTileView(symbol: symbol, color: color.nsColor)
        self.title = settingsLabel(title, 13, 18, .medium, SettingsPalette.title)
        self.control = control
        super.init(frame: .zero)
        [tile, self.title, sub, value, control].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    func show(detail: String, value text: String, failed: Bool = false) {
        sub.text = detail
        sub.isHidden = detail.isEmpty
        sub.color = failed ? SettingsPalette.error : SettingsPalette.faint
        value.text = text
        value.isHidden = text.isEmpty
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let middle = bounds.height / 2, inset = SettingsMetrics.cardRowInset
        tile.frame = NSRect(x: inset, y: middle - 12, width: 24, height: 24)
        let size = control.fittingOrIntrinsicSize
        control.frame = NSRect(x: bounds.width - inset - size.width, y: (middle - size.height / 2).rounded(), width: size.width, height: size.height)
        let count = value.text.isEmpty ? 0 : value.fittingOrIntrinsicSize.width
        value.frame = NSRect(x: control.frame.minX - 10 + 2 - count, y: middle - 9, width: count, height: 18)
        let x = SettingsMetrics.nameInset - 2, width = (count > 0 ? value.frame.minX : control.frame.minX) - 8 - x
        let top = sub.isHidden ? middle - 9 : middle - 17
        title.frame = NSRect(x: x, y: top, width: width, height: 18)
        sub.frame = NSRect(x: x, y: top + 18, width: width, height: 16)
    }
}

/// A number and what to do.
final class ImportStepRow: NSView {
    private let number: Int
    private let words: NSTextField
    init(_ number: Int, _ text: String) {
        self.number = number
        words = settingsLabel(text, 13, 18, .medium, SettingsPalette.title)
        super.init(frame: .zero)
        addSubview(words)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func layout() {
        super.layout()
        words.frame = NSRect(x: 40, y: (bounds.height - 18) / 2, width: bounds.width - 40 - 12, height: 18)
    }
    override func draw(_ dirtyRect: NSRect) {
        let box = NSRect(x: 12, y: (bounds.height - 20) / 2, width: 20, height: 20)
        Draw.box(box, corner: 6, SettingsPalette.chosenRow)
        Draw.text(String(number), .systemFont(ofSize: 12, weight: .semibold), SettingsPalette.title, in: box, alignment: .center)
    }
}

/// One of a list to choose from: what it is, how much is in it, and a box that is ticked.
final class ImportCheckRow: PressView {
    enum Icon {
        case image(NSImage)
        case emoji(String)
        case symbol(String, NSColor)
    }
    private let icon: Icon
    private let title: String, detail: String
    private let action: () -> Void
    var isOn = false { didSet { if isOn != oldValue { needsDisplay = true } } }

    init(icon: Icon, title: String, detail: String, action: @escaping () -> Void) {
        self.icon = icon
        self.title = title
        self.detail = detail
        self.action = action
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        if hovered { Draw.box(bounds, corner: 0, SettingsPalette.hoveredRow) }
        let middle = bounds.midY, tile = NSRect(x: 12, y: middle - 12, width: 24, height: 24)
        switch icon {
        case .image(let image): image.draw(in: tile, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        case .emoji(let e):
            Draw.box(tile, corner: 7, SettingsPalette.chosenRow)
            Draw.text(e, .systemFont(ofSize: 13), .labelColor, in: tile, alignment: .center)
        case .symbol(let name, let color):
            Draw.box(tile, corner: 7, color)
            let ink = Self.ink(on: color)
            if let glyph = IoniconSpaceGlyph.image(forSymbol: name, pointSize: 12) { glyph.drawTinted(ink, in: tile) } else { Draw.symbol(name, 11, .medium, ink, in: tile) }
        }
        let box = NSRect(x: bounds.maxX - 12 - 18, y: middle - 9, width: 18, height: 18)
        if isOn {
            Draw.box(box, corner: 5, SettingsPalette.main)
            Draw.symbol("checkmark", 10, .bold, SettingsPalette.mainInk, in: box)
        } else {
            Draw.edge(box, corner: 5, SettingsPalette.switchOff, width: 1.5)
        }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular), width = min(Draw.width(detail, font), bounds.width / 2)
        Draw.text(detail, font, SettingsPalette.faint, in: NSRect(x: box.minX - 10 - width, y: 0, width: width, height: bounds.height), alignment: .right)
        Draw.text(title, .systemFont(ofSize: 13, weight: .medium), SettingsPalette.title,
                  in: NSRect(x: SettingsMetrics.nameInset, y: 0, width: box.minX - 10 - width - 10 - SettingsMetrics.nameInset, height: bounds.height))
    }

    /// White, or black on a pale colour (an Arc theme's).
    private static func ink(on color: NSColor) -> NSColor {
        guard let c = color.usingColorSpace(.sRGB) else { return .white }
        return ColorContrast.contrast((c.redComponent, c.greenComponent, c.blueComponent), (1, 1, 1)) < 2 ? .black.withAlphaComponent(0.75) : .white
    }

    override func press() { action() }
    override func accessibilityRole() -> NSAccessibility.Role? { .checkBox }
    override func accessibilityLabel() -> String? { detail.isEmpty ? title : "\(title), \(detail)" }
    override func accessibilityValue() -> Any? { isOn ? 1 : 0 }
}

extension NSImage {
    /// A template drawn in one colour in the middle of `rect`.
    func drawTinted(_ color: NSColor, in rect: NSRect) {
        let image = NSImage(size: size, flipped: false) { [self] all in
            draw(in: all)
            color.set()
            all.fill(using: .sourceAtop)
            return true
        }
        image.draw(in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height), from: .zero,
                   operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

/// One browser down the left.
final class ImportSourceRow: PressView {
    let source: ImportSource
    private let icon: NSImage?
    private let action: () -> Void
    var isChosen = false { didSet { if isChosen != oldValue { needsDisplay = true } } }

    init(_ source: ImportSource, action: @escaping () -> Void) {
        self.source = source
        self.action = action
        icon = source.kind == .bookmarksFile ? nil : source.icon
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var ringCorner: CGFloat { 8 }

    override func draw(_ dirtyRect: NSRect) {
        if isChosen || hovered { Draw.box(bounds, corner: 8, isChosen ? SettingsPalette.chosenRow : SettingsPalette.hoveredRow) }
        ImportArt.icon(icon, in: NSRect(x: 7, y: bounds.midY - 14, width: 28, height: 28))
        Draw.text(source.name, .systemFont(ofSize: 13, weight: isChosen ? .semibold : .medium), SettingsPalette.title,
                  in: NSRect(x: 44, y: 0, width: bounds.width - 44 - 9, height: bounds.height))
    }
    override func press() { action() }
    override func accessibilityRole() -> NSAccessibility.Role? { .radioButton }
    override func accessibilityLabel() -> String? { source.name }
    override func accessibilityValue() -> Any? { isChosen ? 1 : 0 }
}

@MainActor
enum ImportArt {
    /// A browser's icon, or a file's tile in the same room.
    static func icon(_ image: NSImage?, in rect: NSRect) {
        guard let image else { return Draw.tile("doc.fill", SettingsRow.Tile.Color.gray.nsColor, .white, in: rect.insetBy(dx: rect.width * 0.09, dy: rect.height * 0.09)) }
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
    }
}

/// Two centred lines, over a page or beside nothing.
final class ImportHeadline: NSView {
    private let big: Bool
    private let title: ImportLabel, detail: ImportLabel

    init(_ title: String = "", _ detail: String = "", big: Bool = false) {
        self.big = big
        self.title = ImportLabel(title, big ? 24 : 17, big ? 30 : 22, big ? .bold : .title, SettingsPalette.title, centred: true)
        self.detail = ImportLabel(detail, big ? 14 : 13, 19, .regular, SettingsPalette.body, centred: true)
        super.init(frame: .zero)
        [self.title, self.detail].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    var height: CGFloat { big ? 55 : 45 }
    func show(_ words: String, _ more: String) {
        title.text = words
        detail.text = more
    }
    override func layout() {
        super.layout()
        title.frame = NSRect(x: 0, y: 0, width: bounds.width, height: big ? 30 : 22)
        detail.frame = NSRect(x: 0, y: height - 19, width: bounds.width, height: 19)
    }
}

/// The browser's icon, a line that fills, and Pesto's.
final class ImportTrack: NSView {
    static let height: CGFloat = 52
    private let icon: NSImage?
    private let track = CALayer(), fill = CALayer()
    private var progress = 0.0

    init(icon: NSImage?) {
        self.icon = icon
        super.init(frame: .zero)
        wantsLayer = true
        for l in [track, fill] {
            l.cornerRadius = 2
            layer?.addSublayer(l)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.progressIndicator)
        setAccessibilityLabel("Import")
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func accessibilityValue() -> Any? { progress }

    func show(_ new: Double) {
        guard new != progress else { return }
        progress = new
        place(animated: window != nil)
    }
    private var line: NSRect { NSRect(x: (bounds.width - 112) / 2, y: bounds.midY - 2, width: 112, height: 4) }

    private func place(animated: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(!animated || ReduceMotion.isOn)
        CATransaction.setAnimationDuration(0.4)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            track.backgroundColor = SettingsPalette.switchOff.cgColor
            fill.backgroundColor = SettingsPalette.main.cgColor
        }
        track.frame = line
        fill.frame = NSRect(x: line.minX, y: line.minY, width: line.width * progress, height: 4)
        CATransaction.commit()
    }
    override func layout() {
        super.layout()
        place(animated: false)
        needsDisplay = true
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        place(animated: false)
    }
    override func draw(_ dirtyRect: NSRect) {
        ImportArt.icon(icon, in: NSRect(x: line.minX - 14 - 52, y: 0, width: 52, height: 52))
        Draw.appIcon(in: NSRect(x: line.maxX + 14 + 5, y: 5, width: 42, height: 42))
    }
}

/// One thing that comes over: its name, how much, and how far it is. What stayed behind opens from the row.
final class ImportProgressRow: PressView {
    private var step: ImportStep
    private let spinner = NSProgressIndicator()
    private var popover: NSPopover?

    init(_ step: ImportStep) {
        self.step = step
        super.init(frame: .zero)
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        addSubview(spinner)
        show(step)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func enabledChanged() {}

    func show(_ new: ImportStep) {
        step = new
        isEnabled = step.hasLeftOut
        if step.state == .working || step.state == .unlocking { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        needsDisplay = true
    }
    override func layout() {
        super.layout()
        spinner.frame = NSRect(x: bounds.width - 28, y: bounds.midY - 8, width: 16, height: 16)
    }
    override func draw(_ dirtyRect: NSRect) {
        let mark = NSRect(x: bounds.width - 28, y: bounds.midY - 8, width: 16, height: 16)
        var failed = false
        switch step.state {
        case .done: Draw.symbol("checkmark", 11.5, .bold, palette.isDark ? NSColor(hex: "#3DBE7C") : NSColor(PestoHue.green.rest), in: mark)
        case .failed:
            failed = true
            Draw.symbol("xmark", 11, .bold, SettingsPalette.error, in: mark)
        default: break
        }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular), width = Draw.width(step.value, font)
        let value = NSRect(x: mark.minX - 10 - width, y: 0, width: width, height: bounds.height)
        Draw.text(step.value, font, failed ? SettingsPalette.error : step.hasLeftOut ? SettingsPalette.main : SettingsPalette.faint, in: value, alignment: .right)
        if step.hasLeftOut, hovered {
            SettingsPalette.main.setFill()
            NSRect(x: value.minX, y: bounds.midY + 7, width: value.width, height: 1).fill()
        }
        let waits = step.state == .waiting || step.state == .skipped
        Draw.text(step.part.title, .systemFont(ofSize: 13, weight: .medium), waits ? SettingsPalette.faint : SettingsPalette.title,
                  in: NSRect(x: 12, y: 0, width: value.minX - 10 - 12, height: bounds.height))
    }
    override func press() {
        guard let report = step.report, step.hasLeftOut else { return }
        let p = NSPopover()
        p.behavior = .transient
        p.contentViewController = NSHostingController(rootView: SkippedList(report: report))
        p.show(relativeTo: NSRect(x: bounds.width - 70, y: 0, width: 42, height: bounds.height), of: self, preferredEdge: .maxY)
        popover = p
    }
    override func accessibilityRole() -> NSAccessibility.Role? { step.hasLeftOut ? .button : .staticText }
    override func accessibilityLabel() -> String? { step.value.isEmpty ? step.part.title : "\(step.part.title), \(step.value)" }
}
