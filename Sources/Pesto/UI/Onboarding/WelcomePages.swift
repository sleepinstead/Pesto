import AppKit

/// A page that is one column in the middle: a few things under each other.
class ImportColumnPage: ImportPageView {
    private var column: CGFloat = 360, gap: CGFloat = 20
    private var items: [(view: NSView, size: NSSize)] = []
    let buttons = ImportButtons()

    /// `height` of each from the top; a narrower `width` stands in the middle of the column.
    func fill(column: CGFloat, gap: CGFloat, _ items: [(view: NSView, height: CGFloat, width: CGFloat?)]) {
        self.column = column
        self.gap = gap
        self.items.forEach { $0.view.removeFromSuperview() }
        self.items = items.map { ($0.view, NSSize(width: $0.width ?? column, height: $0.height)) }
        items.forEach { addSubview($0.view) }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let height = items.reduce(0) { $0 + $1.size.height } + gap * CGFloat(max(0, items.count - 1))
        // A small browser window cuts the gaps first.
        let tight = items.count > 1 ? min(gap, max(8, gap - (height + 24 - bounds.height) / CGFloat(items.count - 1))) : gap
        var y = max(12, ((bounds.height - (height - (gap - tight) * CGFloat(max(0, items.count - 1)))) / 2).rounded())
        for item in items {
            item.view.frame = NSRect(x: ((bounds.width - item.size.width) / 2).rounded(), y: y, width: item.size.width, height: item.size.height)
            y += item.size.height + tight
        }
    }
}

final class WelcomePage: ImportColumnPage {
    override init(model: ImportFlowModel) {
        super.init(model: model)
        buttons.show([.init(title: "Get Started", key: "↩", kind: .hue(.blue)) { model.proceed() }])
        let under = FlippedView()
        under.addSubview(buttons)
        buttons.frame = NSRect(x: 0, y: 6, width: 200, height: 36)
        fill(column: 360, gap: 18, [(AppIconView(), 76, 76), (ImportHeadline("Welcome to Pesto", "A calm browser for your Mac.", big: true), 55, nil), (under, 42, 200)])
    }
    required init?(coder: NSCoder) { fatalError() }

    private final class AppIconView: NSView {
        override func draw(_ dirtyRect: NSRect) { Draw.appIcon(in: bounds) }
        override var clipsToBounds: Bool { get { false } set {} }
    }
}

final class SetupPage: ImportColumnPage {
    private let rows: [(view: ImportRowView, detail: String, isOn: () -> Bool)]

    override init(model: ImportFlowModel) {
        func row(_ symbol: String, _ color: SettingsRow.Tile.Color, _ title: String, _ detail: String, _ isOn: @escaping () -> Bool, _ set: @escaping (Bool) -> Void)
            -> (view: ImportRowView, detail: String, isOn: () -> Bool) {
            let v = SettingsSwitch(label: title)
            v.changed = set
            return (ImportRowView(symbol: symbol, color: color, title: title, control: v), detail, isOn)
        }
        rows = (model.offersDefaultBrowser ? [row("globe", .blue, "Make Pesto the default browser", "Links open in Pesto", { model.makeDefault }, { model.makeDefault = $0 })] : [])
            + [row("power", .green, "Open Pesto at login", "It’s ready when your Mac starts", { model.launchAtLogin }, { model.launchAtLogin = $0 }),
               row("shield.fill", .red, "Block ads", "With the AdAway list", { model.blocksAds }, { model.blocksAds = $0 }),
               row("hand.raised.fill", .purple, "Block trackers", "With Anudeep’s Blacklist", { model.blocksTrackers }, { model.blocksTrackers = $0 })]
        super.init(model: model)
        let box = ImportBox(rows.map(\.view), rowHeight: 50)
        fill(column: 400, gap: 20, [(ImportHeadline("Set up Pesto", "You can change these in Settings."), 45, nil), (box, box.fullHeight, nil), (buttons, 36, nil)])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func refresh() {
        for (view, detail, isOn) in rows {
            let error = view === rows[model.offersDefaultBrowser ? 1 : 0].view ? model.setupError : nil
            view.show(detail: error ?? detail, value: "", failed: error != nil)
            (view.control as? SettingsSwitch)?.isOn = isOn()
        }
        buttons.show([.init(title: "Continue", key: "↩", kind: .hue(.blue), enabled: !model.applyingSetup) { [model] in model.proceed() }])
    }
}

/// While it comes over, and once it is over.
final class ImportRunPage: ImportColumnPage {
    private let track: ImportTrack, headline = ImportHeadline()
    private var box: ImportBox?

    override init(model: ImportFlowModel) {
        track = ImportTrack(icon: model.source?.kind == .bookmarksFile ? nil : model.source?.icon)
        super.init(model: model)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func refresh() {
        guard let run = model.run else { return }
        if box?.rows.count != run.steps.count {
            let box = ImportBox(run.steps.map(ImportProgressRow.init), rowHeight: 34)
            self.box = box
            fill(column: 360, gap: 18, [(track, ImportTrack.height, nil), (headline, headline.height, nil), (box, box.fullHeight, nil), (buttons, 36, nil)])
        }
        headline.show(run.title, run.detail)
        track.show(run.progress)
        for (row, step) in zip(box?.rows ?? [], run.steps) { (row as? ImportProgressRow)?.show(step) }
        func button(_ b: ImportRun.Button?, _ key: String, _ kind: ButtonKind) -> [ImportButtons.Button] {
            b.map { b in [.init(title: b.title, key: key, kind: kind) { [model] in model.perform(b.action) }] } ?? []
        }
        buttons.show(button(run.leave, "esc", .grey) + button(run.main, "↩", .hue(.blue)))
    }
}

final class PinsPage: ImportColumnPage {
    private let grid = PinGrid()

    override init(model: ImportFlowModel) {
        super.init(model: model)
        fill(column: 400, gap: 20, [(ImportHeadline("Pin your favorites", "They stay at the top of the sidebar."), 45, nil), (grid, 170, nil), (buttons, 36, nil)])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func refresh() {
        let picked = model.pickedPins
        grid.show(model.pinCandidates, icon: model.pinIcon, picked: picked) { [model] in model.toggle(pin: $0) }
        buttons.show([.init(title: "Skip", key: "esc") { [model] in model.leave() },
                      .init(title: picked.isEmpty ? "Pin" : "Pin \(picked.count)", key: "↩", kind: .hue(.blue), enabled: !picked.isEmpty) { [model] in model.proceed() }])
    }

    private final class PinGrid: NSView {
        private var cards: [Card] = []
        override var isFlipped: Bool { true }

        func show(_ pins: [PinCandidate], icon: (PinCandidate) -> NSImage?, picked: Set<String>, toggle: @escaping (String) -> Void) {
            if cards.map(\.pin) != pins {
                cards.forEach { $0.removeFromSuperview() }
                cards = pins.map { pin in Card(pin) { toggle(pin.host) } }
                cards.forEach(addSubview)
                needsLayout = true
            }
            for card in cards {
                card.icon = icon(card.pin)
                card.isOn = picked.contains(card.pin.host)
            }
        }
        override func layout() {
            super.layout()
            let width = (bounds.width - 30) / 4
            for (i, card) in cards.enumerated() { card.frame = NSRect(x: CGFloat(i % 4) * (width + 10), y: CGFloat(i / 4) * 90, width: width, height: 80) }
        }
    }

    private final class Card: PressView {
        let pin: PinCandidate
        private let action: () -> Void
        var icon: NSImage? { didSet { if icon !== oldValue { needsDisplay = true } } }
        var isOn = false { didSet { if isOn != oldValue { needsDisplay = true } } }
        init(_ pin: PinCandidate, action: @escaping () -> Void) {
            self.pin = pin
            self.action = action
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }
        override var ringCorner: CGFloat { 10 }
        override func draw(_ dirtyRect: NSRect) {
            Draw.box(bounds, corner: 10, SettingsPalette.card)
            if hovered { Draw.box(bounds, corner: 10, SettingsPalette.hoveredRow) }
            if isOn { Draw.edge(bounds, corner: 10, SettingsPalette.blue, width: 2) } else { Draw.edge(bounds, corner: 10, SettingsPalette.hairline) }
            let tile = NSRect(x: bounds.midX - 14, y: 14, width: 28, height: 28)
            if let icon {
                icon.draw(in: tile, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
            } else {
                // No icon of its own yet, and none is fetched for this: its first letter on a colour of its name's.
                let colors = SpaceColor.allCases.filter { $0 != .graphite }, i = pin.host.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) & 0xFFFF }
                Draw.box(tile, corner: 7, NSColor(hex: colors[i % colors.count].hex))
                Draw.text(String(pin.name.prefix(1)), .systemFont(ofSize: 14, weight: .bold), .white, in: tile, alignment: .center)
            }
            Draw.text(pin.name, .systemFont(ofSize: 12, weight: .medium), SettingsPalette.title, in: NSRect(x: 6, y: 50, width: bounds.width - 12, height: 16), alignment: .center)
        }
        override func press() { action() }
        override func accessibilityRole() -> NSAccessibility.Role? { .checkBox }
        override func accessibilityLabel() -> String? { pin.name }
        override func accessibilityValue() -> Any? { isOn ? 1 : 0 }
    }
}

final class LookPage: ImportColumnPage {
    private let colors: [Swatch], bars: [Picture]

    override init(model: ImportFlowModel) {
        colors = SpaceColor.allCases.map { c in Swatch(c) { model.choose(c) } }
        bars = AddressBarPlacement.allCases.map { place in Picture(place) { model.addressBar = place } }
        super.init(model: model)
        let row = FlippedView(), pictures = FlippedView()
        for (i, swatch) in colors.enumerated() {
            // 28 pt circles from edge to edge, each with 4 pt round it for the ring.
            swatch.frame = NSRect(x: 4 + CGFloat(i) * (396 - 28) / CGFloat(colors.count - 1) - 4, y: -2, width: 36, height: 36)
            row.addSubview(swatch)
        }
        for (i, picture) in bars.enumerated() {
            picture.frame = NSRect(x: CGFloat(i) * 209 - 4, y: -4, width: 203, height: 143)
            pictures.addSubview(picture)
        }
        fill(column: 404, gap: 20, [(ImportHeadline("Make it yours", "Pick a color and a place for the address bar."), 45, nil), (row, 32, nil), (pictures, 135, nil), (buttons, 36, nil)])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func refresh() {
        for swatch in colors { swatch.isChosen = swatch.color == model.color }
        for picture in bars {
            picture.tint = NSColor(hex: (model.color ?? .graphite).hex)
            picture.isChosen = picture.place == model.addressBar
        }
        buttons.show([.init(title: model.endTitle, key: "↩", kind: .hue(.blue)) { [model] in model.proceed() }])
    }

    private final class Swatch: PressView {
        let color: SpaceColor
        private let action: () -> Void
        var isChosen = false { didSet { if isChosen != oldValue { needsDisplay = true } } }
        init(_ color: SpaceColor, action: @escaping () -> Void) {
            self.color = color
            self.action = action
            super.init(frame: .zero)
            toolTip = color.name
        }
        required init?(coder: NSCoder) { fatalError() }
        override var ringCorner: CGFloat { 18 }
        override func draw(_ dirtyRect: NSRect) {
            Draw.box(bounds.insetBy(dx: 4, dy: 4), corner: 14, NSColor(hex: color.hex))
            if isChosen { Draw.edge(bounds, corner: 18, SettingsPalette.blue, width: 2) } else if hovered { Draw.edge(bounds, corner: 18, SettingsPalette.switchOff, width: 2) }
        }
        override func press() { action() }
        override func accessibilityRole() -> NSAccessibility.Role? { .radioButton }
        override func accessibilityLabel() -> String? { color.name }
        override func accessibilityValue() -> Any? { isChosen ? 1 : 0 }
    }

    /// The browser in a few flat boxes, in the chosen colour, with its address where this puts it.
    private final class Picture: PressView {
        let place: AddressBarPlacement
        private let action: () -> Void
        var tint = NSColor.gray { didSet { if tint != oldValue { needsDisplay = true } } }
        var isChosen = false { didSet { if isChosen != oldValue { needsDisplay = true } } }
        init(_ place: AddressBarPlacement, action: @escaping () -> Void) {
            self.place = place
            self.action = action
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }
        private var frameRect: NSRect { NSRect(x: 4, y: 4, width: 195, height: 108) }
        override func drawFocusRingMask() { NSBezierPath(roundedRect: frameRect, xRadius: 10, yRadius: 10).fill() }

        override func draw(_ dirtyRect: NSRect) {
            let dark = palette.isDark, page = NSColor(hex: dark ? "#1B1C1E" : "#FFFFFF"), bar = NSColor(hex: dark ? "#6B6F77" : "#9CA3AE"), soft = NSColor(hex: dark ? "#33363B" : "#E4E7EB")
            let lite = NSColor.white.withAlphaComponent(0.42), strong = NSColor.white.withAlphaComponent(0.92), toolbar = place == .toolbar
            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: NSColor, _ corner: CGFloat) {
                Draw.box(NSRect(x: 4 + x, y: 4 + y, width: w, height: h), corner: corner, color)
            }
            Draw.box(frameRect, corner: 10, tint)
            for i in 0..<3 { box(10 + CGFloat(i) * 7, 11, 4, 4, lite, 2) }
            for i in 0..<4 { box(10, 28 + CGFloat(i) * 14, 40, 8, i == 0 && !toolbar ? strong : lite, 3) }
            box(60, 6, 129, 96, page, 5)
            if toolbar {
                box(70, 13, 62, 8, bar, 3)
                box(60, 27, 129, 1, soft, 0)
            }
            for (i, width) in [100, 84, 94, 52].enumerated() { box(70, (toolbar ? 38 : 20) + CGFloat(i) * 13, CGFloat(width), 5, soft, 2.5) }
            let ring = NSRect(x: 0, y: 0, width: 203, height: 116)
            if isChosen { Draw.edge(ring, corner: 14, SettingsPalette.blue, width: 2) } else if hovered { Draw.edge(ring, corner: 14, SettingsPalette.switchOff, width: 2) }
            Draw.text(place.title, .systemFont(ofSize: 13, weight: .medium), SettingsPalette.title, in: NSRect(x: 0, y: 121, width: bounds.width, height: 18), alignment: .center)
        }
        override func press() { action() }
        override func accessibilityRole() -> NSAccessibility.Role? { .radioButton }
        override func accessibilityLabel() -> String? { place.title }
        override func accessibilityValue() -> Any? { isChosen ? 1 : 0 }
    }
}
