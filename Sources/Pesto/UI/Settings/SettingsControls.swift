import AppKit
import SwiftUI

/// The measures of Settings' pages: boxes of rows 42 pt and taller, as Dia's are, 24 pt from the page's edges.
enum SettingsMetrics {
    static let corner: CGFloat = 14
    static let headerHeight: CGFloat = 52
    static let paneInset: CGFloat = 24
    static let sectionGap: CGFloat = 24
    static let cardCorner: CGFloat = 10
    static let cardRowInset: CGFloat = 12
    static let cardRowHeight: CGFloat = 42
    static let rowGap: CGFloat = 10
    static let tile: CGFloat = 20
}

/// Settings in the dialogs' colours, dark and light.
enum SettingsPalette {
    static let window = DialogPalette.dynamic { NSColor($0.card) }
    static let list = DialogPalette.dynamic { NSColor($0.settingsList) }
    static let edge = DialogPalette.dynamic { NSColor($0.ink, alpha: $0.edgeOpacity) }
    static let title = DialogPalette.dynamic { NSColor($0.title) }
    static let body = DialogPalette.dynamic { NSColor($0.body) }
    static let faint = DialogPalette.dynamic { NSColor($0.faint) }
    static let main = DialogPalette.dynamic { NSColor($0.main) }
    static let mainInk = DialogPalette.dynamic { NSColor($0.mainInk) }
    static let error = DialogPalette.dynamic { NSColor($0.error) }
    /// A box of rows, and the lines round it and between them.
    static let card = DialogPalette.dynamic { NSColor($0.box) }
    /// The search field, which stands on the list's darker ground.
    static let searchFill = DialogPalette.dynamic { $0.isDark ? NSColor($0.box) : .white }
    static let hairline = DialogPalette.dynamic { NSColor($0.ink, alpha: $0.lineOpacity) }
    static let fieldEdge = DialogPalette.dynamic { NSColor($0.fieldEdge) }
    static let hoveredRow = DialogPalette.dynamic { NSColor($0.ink, alpha: $0.hoverOpacity) }
    static let chosenRow = DialogPalette.dynamic { NSColor($0.ink, alpha: $0.keyOpacity) }
    /// A row picked up to be moved.
    static let lifted = DialogPalette.dynamic { NSColor($0.button(.grey).rest.over($0.card)) }
    static let switchOff = DialogPalette.dynamic { NSColor($0.switchOff) }
    static let dim = DialogPalette.dynamic { NSColor(.black, alpha: $0.dimOpacity) }
    /// What a shortcut shares its keys with, said in amber.
    static let warning = DialogPalette.dynamic { $0.isDark ? NSColor(srgbRed: 0.941, green: 0.651, blue: 0.227, alpha: 1) : NSColor(srgbRed: 0.541, green: 0.322, blue: 0, alpha: 1) }
    /// A row a search found.
    static let found = DialogPalette.dynamic { NSColor($0.ink, alpha: $0.isDark ? 0.18 : 0.12) }
}

extension SettingsRow.Tile.Color {
    var nsColor: NSColor {
        func rgb(_ hex: String) -> NSColor { NSColor(hex: hex) }
        switch self {
        case .blue: return NSColor(PestoHue.blue.rest)
        case .green: return NSColor(PestoHue.green.rest)
        case .red: return NSColor(PestoHue.red.rest)
        case .purple: return NSColor(PestoHue.purple.rest)
        case .orange: return rgb("#FF6A13")
        case .yellow: return rgb("#E09C00")
        case .indigo: return rgb("#5663FF")
        case .teal: return rgb("#00A5BF")
        case .gray: return DialogPalette.dynamic { NSColor(hex: $0.isDark ? "#707279" : "#7C8088") }
        }
    }
}

/// A view whose layer's colours follow light and dark, drawn from the top.
class SettingsLayerView: NSView {
    var fill: NSColor? { didSet { needsDisplay = true } }
    var edge: NSColor? { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.backgroundColor = fill?.cgColor
        layer?.borderColor = edge?.cgColor
        layer?.borderWidth = edge == nil ? 0 : 1
    }
    init(fill: NSColor? = nil, corner: CGFloat = 0, edge: NSColor? = nil) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = corner
        layer?.cornerCurve = .continuous
        self.fill = fill
        self.edge = edge
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// Pesto's switch: 34 × 20 pt, ink while it is on. PestoSwitchStyle's twin.
final class SettingsSwitch: PressView {
    static let size = NSSize(width: 34, height: 20)
    var changed: (Bool) -> Void = { _ in }
    private let label: String
    private let track = CALayer(), knob = CALayer()

    /// The welcome's is bigger.
    private let scale: CGFloat
    private var full: NSSize { NSSize(width: Self.size.width * scale, height: Self.size.height * scale) }

    init(label: String, scale: CGFloat = 1) {
        self.label = label
        self.scale = scale
        super.init(frame: NSRect(x: 0, y: 0, width: Self.size.width * scale, height: Self.size.height * scale))
        wantsLayer = true
        track.cornerRadius = full.height / 2
        knob.cornerRadius = 8 * scale
        knob.shadowOffset = CGSize(width: 0, height: 1)
        knob.shadowRadius = 1
        knob.shadowOpacity = 0.3
        layer?.addSublayer(track)
        layer?.addSublayer(knob)
        place(animated: false)
    }
    required init?(coder: NSCoder) { fatalError() }

    /// The setting it shows. Setting it tells nobody.
    var isOn = false { didSet { if isOn != oldValue { place(animated: window != nil) } } }

    override var intrinsicContentSize: NSSize { full }
    override var ringCorner: CGFloat { full.height / 2 }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { place(animated: false) }

    private func place(animated: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(!animated || ReduceMotion.isOn)
        CATransaction.setAnimationDuration(0.14)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            track.backgroundColor = (isOn ? SettingsPalette.main : SettingsPalette.switchOff).cgColor
            knob.backgroundColor = (isOn ? SettingsPalette.mainInk : .white).cgColor
            knob.shadowColor = NSColor.black.cgColor
        }
        track.frame = CGRect(origin: .zero, size: full)
        knob.frame = CGRect(x: isOn ? full.width - 18 * scale : 2 * scale, y: 2 * scale, width: 16 * scale, height: 16 * scale)
        CATransaction.commit()
    }

    override func press() {
        isOn.toggle()
        changed(isOn)
    }
    override func accessibilityRole() -> NSAccessibility.Role? { .checkBox }
    override func accessibilitySubrole() -> NSAccessibility.Subrole? { .switch }
    override func accessibilityLabel() -> String? { label }
    override func accessibilityValue() -> Any? { isOn ? 1 : 0 }
}

/// A grey button that opens a menu: the choice on it, with ⌃⌄ after it.
final class SettingsPopup: SpringView {
    struct Item: Equatable {
        var title: String
        var help = ""
        var image: NSImage?
        /// A separator before it.
        var starts = false
        /// A small heading before it.
        var heading: String?
        /// Ticked on its own (several can be); nil for a menu with one choice.
        var isOn: Bool?
        var isEnabled = true
    }

    let label: String
    var items: [Item] = [] { didSet { if items != oldValue { changed() } } }
    var selection = 0 { didSet { if selection != oldValue { changed() } } }
    /// What it reads instead of the chosen item, for a menu with several ticks.
    var value: String? { didSet { if value != oldValue { changed() } } }
    var maxWidth: CGFloat = 240
    var picked: (Int) -> Void = { _ in }

    init(label: String) {
        self.label = label
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func changed() {
        invalidateIntrinsicContentSize()
        superview?.needsLayout = true
        needsDisplay = true
    }

    private static let font = NSFont.systemFont(ofSize: ButtonSize.small.font, weight: .semibold)
    private static let arrows: CGFloat = 13
    private var chosen: Item? { items.indices.contains(selection) ? items[selection] : nil }
    private var shown: String { value ?? chosen?.title ?? "" }
    private var picture: NSImage? { value == nil ? chosen?.image : nil }

    override var intrinsicContentSize: NSSize {
        let words = Draw.width(shown, Self.font) + (picture == nil ? 0 : 20)
        return NSSize(width: min(maxWidth, words + Self.arrows + 2 * size.padding), height: size.height)
    }
    override func draw(_ dirtyRect: NSRect) {
        let colors = isEnabled ? palette.button(.grey) : palette.offButton(size), now = FrameClock.now
        Draw.box(bounds, corner: ButtonMotion.corner(of: size, hover: answer.roundness(at: now)), NSColor(answer.fill(colors, at: now)))
        let ink = NSColor(colors.label)
        var words = NSRect(x: size.padding, y: 0, width: bounds.width - (2 * size.padding + Self.arrows - 1), height: bounds.height)
        if let picture {
            picture.draw(in: NSRect(x: words.minX, y: (bounds.height - 14) / 2, width: 14, height: 14), from: .zero, operation: .sourceOver,
                         fraction: isEnabled ? 1 : 0.45, respectFlipped: true, hints: nil)
            words.origin.x += 20
            words.size.width -= 20
        }
        Draw.text(shown, Self.font, ink, in: words)
        Draw.symbol("chevron.up.chevron.down", 8.5, .bold, ink.withAlphaComponent(0.7),
                    in: NSRect(x: bounds.maxX - size.padding - 8, y: 0, width: 8, height: bounds.height))
    }

    override func press() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for (i, item) in items.enumerated() {
            if item.starts { menu.addItem(.separator()) }
            if let heading = item.heading { menu.addItem(.sectionHeader(title: heading)) }
            let m = NSMenuItem(title: item.title, action: #selector(pick(_:)), keyEquivalent: "")
            m.target = self
            m.tag = i
            m.image = item.image
            m.toolTip = item.help.isEmpty ? nil : item.help
            m.state = item.isOn ?? (i == selection && value == nil) ? .on : .off
            m.isEnabled = item.isEnabled
            menu.addItem(m)
        }
        menu.minimumWidth = bounds.width
        pressed = true
        menu.toggle(from: self, at: NSPoint(x: 0, y: bounds.maxY + 4))
        endPress()
    }
    @objc private func pick(_ item: NSMenuItem) { picked(item.tag) }
    override func mouseDown(with event: NSEvent) { if isEnabled { press() } }
    override func accessibilityRole() -> NSAccessibility.Role? { .popUpButton }
    override func accessibilityLabel() -> String? { label }
    override func accessibilityValue() -> Any? { shown }
}

/// A slider with its value after it.
final class SettingsSlider: NSView {
    private static let track: CGFloat = 150, valueWidth: CGFloat = 46
    private let slider = NSSlider()
    private let value = NSTextField(labelWithString: "")
    private let step: Double
    var changed: (Double) -> Void = { _ in }
    var isEnabled = true {
        didSet {
            slider.isEnabled = isEnabled
            alphaValue = isEnabled ? 1 : 0.45
        }
    }

    init(label: String, range: ClosedRange<Double>, step: Double) {
        self.step = step
        super.init(frame: .zero)
        slider.cell = Cell()
        slider.minValue = range.lowerBound
        slider.maxValue = range.upperBound
        slider.isContinuous = true
        slider.target = self
        slider.action = #selector(moved)
        slider.setAccessibilityLabel(label)
        value.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        value.textColor = SettingsPalette.body
        value.alignment = .right
        addSubview(slider)
        addSubview(value)
        frame.size = intrinsicContentSize
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: Self.track + 8 + max(Self.valueWidth, value.intrinsicContentSize.width.rounded(.up)), height: 22) }
    override func layout() {
        super.layout()
        slider.frame = NSRect(x: 0, y: 1, width: Self.track, height: 20)
        value.frame = NSRect(x: Self.track + 8, y: 3, width: bounds.width - Self.track - 8, height: 16)
    }
    func show(_ v: Double, label: String) {
        if slider.doubleValue != v { slider.doubleValue = v }
        if value.stringValue != label {
            value.stringValue = label
            invalidateIntrinsicContentSize()
            superview?.needsLayout = true
            needsLayout = true
        }
        slider.setAccessibilityValueDescription(label)
    }
    @objc private func moved() {
        let v = slider.minValue + ((slider.doubleValue - slider.minValue) / step).rounded() * step
        changed(min(max(v, slider.minValue), slider.maxValue))
    }

    /// A 4 pt track, ink up to a 16 pt white knob.
    private final class Cell: NSSliderCell {
        override var knobThickness: CGFloat { 16 }
        override func barRect(flipped: Bool) -> NSRect {
            let b = controlView?.bounds ?? .zero
            return NSRect(x: 2, y: b.midY - 2, width: b.width - 4, height: 4)
        }
        override func knobRect(flipped: Bool) -> NSRect {
            let b = controlView?.bounds ?? .zero
            let part = maxValue > minValue ? (doubleValue - minValue) / (maxValue - minValue) : 0
            return NSRect(x: 2 + (b.width - 20) * part, y: b.midY - 8, width: 16, height: 16)
        }
        override func drawBar(inside rect: NSRect, flipped: Bool) {
            let bar = barRect(flipped: flipped), knob = knobRect(flipped: flipped)
            Draw.box(bar, corner: 2, SettingsPalette.switchOff)
            Draw.box(NSRect(x: bar.minX, y: bar.minY, width: max(0, knob.midX - bar.minX), height: 4), corner: 2, SettingsPalette.main)
        }
        override func drawKnob(_ knobRect: NSRect) {
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = .black.withAlphaComponent(0.4)
            shadow.shadowBlurRadius = 2
            shadow.shadowOffset = NSSize(width: 0, height: -1)
            shadow.set()
            Draw.box(knobRect, corner: 8, .white)
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

/// A one-line field in a box, ringed while it has the keys. Kept when it is left or Return is pressed.
final class SettingsTextField: NSView, NSTextFieldDelegate {
    let field = Field()
    var committed: (String) -> Void = { _ in }
    /// Called at every change, for a search.
    var typed: ((String) -> Void)?
    /// A key the field's own editing would take, first: true when it is used up.
    var command: ((Selector) -> Bool)?
    /// Left without a change of the keyboard elsewhere (the search shows its results on focus).
    var focusChanged: (Bool) -> Void = { _ in }
    private let symbol: String?
    private let fill: NSColor
    private let corner: CGFloat
    /// The ✕ at its end, for a field that goes away when it is done with.
    var clear: GlyphButton? { didSet { oldValue?.removeFromSuperview(); clear.map(addSubview); needsLayout = true } }
    private(set) var isFocused = false { didSet { if isFocused != oldValue { needsDisplay = true; focusChanged(isFocused) } } }

    init(label: String, placeholder: String, size: NSSize = NSSize(width: 210, height: 28), symbol: String? = nil, fill: NSColor = SettingsPalette.window, corner: CGFloat = 9) {
        self.symbol = symbol
        self.fill = fill
        self.corner = corner
        super.init(frame: NSRect(origin: .zero, size: size))
        let font = NSFont.systemFont(ofSize: symbol == nil ? 12.5 : 13)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = font
        field.textColor = SettingsPalette.title
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [.font: font, .foregroundColor: SettingsPalette.faint])
        field.cell?.isScrollable = true
        field.cell?.usesSingleLineMode = true
        field.delegate = self
        field.focused = { [weak self] in self?.isFocused = true }
        field.setAccessibilityLabel(label)
        addSubview(field)
    }
    required init?(coder: NSCoder) { fatalError() }

    final class Field: NSTextField {
        var focused: () -> Void = {}
        override func becomeFirstResponder() -> Bool {
            let took = super.becomeFirstResponder()
            if took { focused() }
            return took
        }
    }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { frame.size }
    override var clipsToBounds: Bool { get { false } set {} }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
    override func draw(_ dirtyRect: NSRect) {
        Draw.box(bounds, corner: corner, fill)
        if isFocused { Draw.edge(bounds, corner: corner, SettingsPalette.main, width: 2) } else { Draw.edge(bounds, corner: corner, SettingsPalette.fieldEdge) }
        if let symbol { Draw.symbol(symbol, 12, .semibold, SettingsPalette.faint, in: NSRect(x: 9, y: 0, width: 14, height: bounds.height)) }
    }
    override func layout() {
        super.layout()
        let left: CGFloat = symbol == nil ? 7 : 28, height = field.intrinsicContentSize.height
        field.frame = NSRect(x: left, y: ((bounds.height - height) / 2).rounded(), width: bounds.width - left - (clear == nil ? 7 : 28), height: height)
        clear?.frame = NSRect(x: bounds.width - 25, y: (bounds.height - 20) / 2, width: 20, height: 20)
    }
    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(field) }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .iBeam) }

    func show(_ text: String) { if field.currentEditor() == nil, field.stringValue != text { field.stringValue = text } }
    func controlTextDidChange(_ obj: Notification) { typed?(field.stringValue) }
    func controlTextDidEndEditing(_ obj: Notification) {
        isFocused = false
        committed(field.stringValue)
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool { command?(selector) ?? false }
}

/// The keys of a shortcut, a cap each.
@MainActor
enum SettingsKeyCaps {
    static let gap: CGFloat = 3
    private static func font(_ height: CGFloat) -> NSFont { .systemFont(ofSize: 12, weight: .semibold) }

    static func width(_ caps: [String], height: CGFloat = 22) -> CGFloat {
        caps.reduce(0) { $0 + capWidth($1, height) } + CGFloat(max(0, caps.count - 1)) * gap
    }
    private static func capWidth(_ cap: String, _ height: CGFloat) -> CGFloat { max(height, Draw.width(cap, font(height)) + 10) }

    static func draw(_ caps: [String], at origin: NSPoint, height: CGFloat = 22, fill: NSColor, ink: NSColor) {
        var x = origin.x
        for cap in caps {
            let box = NSRect(x: x, y: origin.y, width: capWidth(cap, height), height: height)
            Draw.box(box, corner: 6, fill)
            Draw.text(cap, font(height), ink, in: box, alignment: .center)
            x = box.maxX + gap
        }
    }
}

// MARK: - The same controls in the SwiftUI blocks

/// `SettingsPopup` for a SwiftUI block.
struct SettingsMenuPicker: NSViewRepresentable {
    let label: String
    let items: [SettingsPopup.Item]
    let selection: Int
    /// What it reads instead of the choice: a menu that acts ("Add Site").
    var value: String?
    var maxWidth: CGFloat = 240
    let pick: (Int) -> Void

    func makeNSView(context: Context) -> SettingsPopup {
        let view = SettingsPopup(label: label)
        view.setContentHuggingPriority(.required, for: .horizontal)
        update(view, context)
        return view
    }
    func updateNSView(_ view: SettingsPopup, context: Context) { update(view, context) }
    private func update(_ view: SettingsPopup, _ context: Context) {
        view.items = items
        view.selection = selection
        view.value = value
        view.maxWidth = maxWidth
        view.picked = pick
        view.isEnabled = context.environment.isEnabled
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SettingsPopup, context: Context) -> CGSize? { nsView.intrinsicContentSize }
}

extension SettingsMenuPicker {
    /// One choice out of `options`, by value.
    init<V: Equatable>(_ label: String, options: [(String, V)], selection: Binding<V>, separatorBefore: V? = nil, maxWidth: CGFloat = 240) {
        self.init(label: label, items: options.map { SettingsPopup.Item(title: $0.0, starts: $0.1 == separatorBefore) },
                  selection: options.firstIndex { $0.1 == selection.wrappedValue } ?? 0, maxWidth: maxWidth) { selection.wrappedValue = options[$0].1 }
    }
}
