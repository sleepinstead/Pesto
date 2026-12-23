import AppKit
import SwiftUI

/// Dia's Settings, measured on Dia 1.62 (Dec 2026): 778 × 600 pt, a 196 pt list of sections, cards 541 pt wide with
/// 42.5 pt rows, 26 × 15 pt switches and 20 pt buttons.
enum SettingsMetrics {
    static let windowSize = CGSize(width: 778, height: 600)
    static let sidebarWidth: CGFloat = 196
    static let headerHeight: CGFloat = 52
    /// Cards stand 20 pt inside the page, their text 10 pt inside them.
    static let paneInset: CGFloat = 20
    static let cardWidth: CGFloat = 541
    static let cardCorner: CGFloat = 10
    static let cardRowInset: CGFloat = 10
    static let cardRowHeight: CGFloat = 42.5
    /// A row with pictures to pick from.
    static let pictureRowHeight: CGFloat = 81
    static let buttonHeight: CGFloat = 20
    static let controlHeight: CGFloat = 24
}

/// Dia's Settings colours, dark and light.
enum SettingsPalette {
    private static func dynamic(dark: NSColor, light: NSColor) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light }
    }
    private static func gray(_ v: Int) -> NSColor { NSColor(srgbRed: CGFloat(v) / 255, green: CGFloat(v) / 255, blue: CGFloat(v) / 255, alpha: 1) }
    private static func white(_ a: CGFloat) -> NSColor { NSColor.white.withAlphaComponent(a) }
    private static func black(_ a: CGFloat) -> NSColor { NSColor.black.withAlphaComponent(a) }

    static let window = dynamic(dark: NSColor(srgbRed: 40 / 255, green: 40 / 255, blue: 39 / 255, alpha: 1), light: gray(246))
    static let sidebar = dynamic(dark: gray(68), light: gray(232))
    static let sidebarEdge = dynamic(dark: gray(0), light: black(0.12))
    static let card = dynamic(dark: NSColor(srgbRed: 46 / 255, green: 46 / 255, blue: 45 / 255, alpha: 1), light: gray(255))
    /// Dia's cards have no edge in dark; on light's near-white page one shows where a card ends.
    static let cardEdge = dynamic(dark: .clear, light: black(0.07))
    static let hairline = dynamic(dark: white(0.1), light: black(0.08))
    static let selection = NSColor(srgbRed: 62 / 255, green: 124 / 255, blue: 230 / 255, alpha: 1)
    static let sectionIcon = dynamic(dark: gray(170), light: gray(105))
    static let sectionText = dynamic(dark: white(0.9), light: black(0.85))
    static let info = dynamic(dark: gray(160), light: gray(125))
    /// A chosen row of a list (the shortcuts), and a hovered one.
    static let selectedRow = dynamic(dark: white(0.1), light: black(0.06))
    static let hoveredRow = dynamic(dark: white(0.04), light: black(0.03))
    static let button = dynamic(dark: white(0.12), light: black(0.06))
    static let pressedButton = dynamic(dark: white(0.2), light: black(0.12))
    static let field = dynamic(dark: white(0.07), light: black(0.05))
}

extension SettingsRow.Tile.Color {
    var nsColor: NSColor {
        switch self {
        case .blue: return .systemBlue
        case .green: return .systemGreen
        case .red: return .systemRed
        case .purple: return .systemPurple
        case .orange: return .systemOrange
        case .yellow: return .systemYellow
        case .gray: return .systemGray
        case .indigo: return .systemIndigo
        case .teal: return .systemTeal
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

final class SettingsSwitch: NSSwitch {
    var changed: (Bool) -> Void = { _ in }
    init(label: String) {
        super.init(frame: .zero)
        controlSize = .mini
        target = self
        action = #selector(flipped)
        setAccessibilityLabel(label)
        sizeToFit()
    }
    required init?(coder: NSCoder) { fatalError() }
    var isOn: Bool {
        get { state == .on }
        set { if isOn != newValue { state = newValue ? .on : .off } }
    }
    @objc private func flipped() { changed(isOn) }
}

/// What a press on a control does and how it looks while pressed, for the buttons and menus drawn here.
class SettingsPressView: NSView {
    var isEnabled = true { didSet { if isEnabled != oldValue { alphaValue = isEnabled ? 1 : 0.4 } } }
    fileprivate(set) var pressed = false { didSet { needsDisplay = true } }
    fileprivate(set) var hovered = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { isEnabled && NSApp.isFullKeyboardAccessEnabled }
    override var mouseDownCanMoveWindow: Bool { false }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 5, yRadius: 5).fill() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func viewDidHide() {
        super.viewDidHide()
        hovered = false
    }
    func press() {}
    override func keyDown(with event: NSEvent) {
        if isEnabled, event.keyCode == 49 { press() } else { super.keyDown(with: event) }
    }
    override func isAccessibilityElement() -> Bool { true }
    override func isAccessibilityEnabled() -> Bool { isEnabled }
    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        press()
        return true
    }
}

final class SettingsButton: SettingsPressView {
    var action: () -> Void
    var title: String { didSet { if title != oldValue { invalidateIntrinsicContentSize(); needsDisplay = true } } }

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
        super.init(frame: .zero)
        frame.size = intrinsicContentSize
    }
    required init?(coder: NSCoder) { fatalError() }

    private var text: NSAttributedString {
        NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.labelColor])
    }
    override var intrinsicContentSize: NSSize { NSSize(width: (text.size().width + 16).rounded(.up), height: SettingsMetrics.buttonHeight) }
    override func draw(_ dirtyRect: NSRect) {
        (pressed || hovered ? SettingsPalette.pressedButton : SettingsPalette.button).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 5, yRadius: 5).fill()
        let size = text.size()
        text.draw(at: NSPoint(x: ((bounds.width - size.width) / 2).rounded(), y: ((bounds.height - size.height) / 2).rounded()))
    }
    override func press() { action() }
    override func mouseDown(with event: NSEvent) {
        guard isEnabled, let window else { return }
        pressed = true
        while let e = window.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
            pressed = bounds.contains(convert(e.locationInWindow, from: nil))
            if e.type == .leftMouseUp { break }
        }
        let fires = pressed
        pressed = false
        if fires { action() }
    }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { title }
}

/// A menu's button as Dia draws one: the value in grey with ⌃⌄ after it, no box.
final class SettingsPopup: SettingsPressView {
    struct Item: Equatable {
        var title: String
        var help = ""
        /// A separator before it.
        var starts = false
        /// Ticked on its own (several can be); nil for a menu with one choice.
        var isOn: Bool?
    }

    let label: String
    var items: [Item] = [] { didSet { if items != oldValue { changed() } } }
    var selection = 0 { didSet { if selection != oldValue { changed() } } }
    /// What it reads instead of the chosen item, for a menu with several ticks.
    var value: String? { didSet { if value != oldValue { changed() } } }
    var maxWidth: CGFloat = 260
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

    private var shown: String { value ?? (items.indices.contains(selection) ? items[selection].title : "") }
    private var text: NSAttributedString {
        let p = NSMutableParagraphStyle()
        p.lineBreakMode = .byTruncatingMiddle
        return NSAttributedString(string: shown, attributes: [.font: NSFont.systemFont(ofSize: 13), .paragraphStyle: p,
                                                              .foregroundColor: hovered || pressed ? NSColor.labelColor : NSColor.secondaryLabelColor])
    }
    private static let arrows = NSImage(systemSymbolName: "chevron.up.chevron.down", accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 9, weight: .semibold))

    override var intrinsicContentSize: NSSize { NSSize(width: min(maxWidth, (text.size().width).rounded(.up) + 14), height: 22) }
    override func draw(_ dirtyRect: NSRect) {
        let size = text.size()
        text.draw(in: NSRect(x: 0, y: ((bounds.height - size.height) / 2).rounded(), width: bounds.width - 14, height: size.height))
        guard let arrows = Self.arrows?.withSymbolConfiguration(.init(paletteColors: [hovered || pressed ? .labelColor : .secondaryLabelColor])) else { return }
        arrows.draw(in: NSRect(x: bounds.width - arrows.size.width, y: ((bounds.height - arrows.size.height) / 2).rounded(), width: arrows.size.width,
                               height: arrows.size.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    override func press() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.font = .systemFont(ofSize: 13)
        for (i, item) in items.enumerated() {
            if item.starts { menu.addItem(.separator()) }
            let m = NSMenuItem(title: item.title, action: #selector(pick(_:)), keyEquivalent: "")
            m.target = self
            m.tag = i
            m.toolTip = item.help.isEmpty ? nil : item.help
            m.state = item.isOn ?? (i == selection) ? .on : .off
            menu.addItem(m)
        }
        pressed = true
        // The chosen item over the value, as a pop-up button opens; a menu of ticks hangs under it.
        let current = items.contains { $0.isOn != nil } ? nil : menu.items.first { !$0.isSeparatorItem && $0.tag == selection }
        menu.toggle(from: self, at: NSPoint(x: -22, y: current == nil ? bounds.maxY + 4 : 0), positioning: current)
        pressed = false
        hovered = false
    }
    @objc private func pick(_ item: NSMenuItem) { picked(item.tag) }
    override func mouseDown(with event: NSEvent) { if isEnabled { press() } }
    override func accessibilityRole() -> NSAccessibility.Role? { .popUpButton }
    override func accessibilityLabel() -> String? { label }
    override func accessibilityValue() -> Any? { shown }
}

/// A slider with its value before it.
final class SettingsSlider: NSView {
    private let slider = NSSlider()
    private let value = NSTextField(labelWithString: "")
    private let step: Double
    var changed: (Double) -> Void = { _ in }

    init(label: String, range: ClosedRange<Double>, step: Double) {
        self.step = step
        super.init(frame: NSRect(x: 0, y: 0, width: 216, height: 22))
        slider.minValue = range.lowerBound
        slider.maxValue = range.upperBound
        slider.controlSize = .small
        slider.target = self
        slider.action = #selector(moved)
        slider.setAccessibilityLabel(label)
        value.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        value.textColor = .secondaryLabelColor
        value.alignment = .right
        addSubview(slider)
        addSubview(value)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var intrinsicContentSize: NSSize { NSSize(width: 216, height: 22) }
    override func layout() {
        super.layout()
        value.frame = NSRect(x: 0, y: 3, width: 86, height: 16)
        slider.frame = NSRect(x: 96, y: 1, width: bounds.width - 96, height: 20)
    }
    func show(_ v: Double, label: String) {
        if slider.doubleValue != v { slider.doubleValue = v }
        if value.stringValue != label { value.stringValue = label }
        slider.setAccessibilityValueDescription(label)
    }
    @objc private func moved() {
        let v = slider.minValue + ((slider.doubleValue - slider.minValue) / step).rounded() * step
        changed(min(max(v, slider.minValue), slider.maxValue))
    }
}

/// A one-line field in a soft box, kept when it is left or Return is pressed.
final class SettingsTextField: NSView, NSTextFieldDelegate {
    let field = NSTextField()
    var committed: (String) -> Void = { _ in }

    init(label: String, placeholder: String, width: CGFloat = 230) {
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 24))
        wantsLayer = true
        layer?.cornerRadius = 5
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 12)
        field.placeholderString = placeholder
        field.cell?.isScrollable = true
        field.cell?.usesSingleLineMode = true
        field.delegate = self
        field.setAccessibilityLabel(label)
        addSubview(field)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var intrinsicContentSize: NSSize { frame.size }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = SettingsPalette.field.cgColor }
    override func layout() {
        super.layout()
        field.frame = NSRect(x: 6, y: 4, width: bounds.width - 12, height: 16)
    }
    func show(_ text: String) { if field.currentEditor() == nil, field.stringValue != text { field.stringValue = text } }
    func controlTextDidEndEditing(_ obj: Notification) { committed(field.stringValue) }
}

// MARK: - The same controls in the SwiftUI blocks

/// `SettingsPopup` for a SwiftUI block.
struct SettingsMenuPicker: NSViewRepresentable {
    let label: String
    let items: [SettingsPopup.Item]
    let selection: Int
    var maxWidth: CGFloat = 260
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
        view.maxWidth = maxWidth
        view.picked = pick
        view.isEnabled = context.environment.isEnabled
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SettingsPopup, context: Context) -> CGSize? { nsView.intrinsicContentSize }
}

extension SettingsMenuPicker {
    /// One choice out of `options`, by value.
    init<V: Equatable>(_ label: String, options: [(String, V)], selection: Binding<V>, separatorBefore: V? = nil, maxWidth: CGFloat = 260) {
        self.init(label: label, items: options.map { SettingsPopup.Item(title: $0.0, starts: $0.1 == separatorBefore) },
                  selection: options.firstIndex { $0.1 == selection.wrappedValue } ?? 0, maxWidth: maxWidth) { selection.wrappedValue = options[$0].1 }
    }
}

/// `SettingsButton`'s look for SwiftUI buttons, set once on each block.
struct SettingsButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(minHeight: SettingsMetrics.buttonHeight)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(nsColor: configuration.isPressed || hovered && enabled ? SettingsPalette.pressedButton : SettingsPalette.button)))
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
    }
}
