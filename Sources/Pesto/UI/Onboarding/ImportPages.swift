import AppKit
import PestoCore
import SwiftUI

/// A page of the import, with its buttons side by side in the middle: the one for Esc and the one for Return.
class ImportPageOnStage: SetupPage {
    private(set) var main: FlatButton?
    private(set) var buttonsEnd: CGFloat = 0
    /// A press right after the page turned was the second of a double click.
    var isTurning: () -> Bool = { false }

    func buttons(_ leave: String?, _ main: String?, top: CGFloat, order: Double) {
        let row = FlippedView(frame: .zero), model = model
        var x: CGFloat = 0
        func add(_ title: String, key: String, kind: ButtonKind, width: CGFloat, act: @escaping () -> Void) -> FlatButton {
            let button = FlatButton(title, key: key, kind: kind, size: .setup) { [weak self] in if self?.isTurning() == false { act() } }
            button.frame = NSRect(x: x, y: 0, width: width, height: 48)
            row.addSubview(button)
            x += width + 8
            return button
        }
        if let leave { _ = add(leave, key: "esc", kind: .grey, width: 148) { model.leave() } }
        if let main { self.main = add(main, key: "↩", kind: .main, width: 196) { model.proceed() } }
        row.frame = NSRect(x: ((SetupStage.width - x + 8) / 2).rounded(), y: top, width: x - 8, height: 48)
        buttonsEnd = row.frame.maxX
        self.add(row, order: order)
    }
}

final class ImportPickPage: ImportPageOnStage {
    init(_ model: ImportFlowModel, hover: @escaping (SetupStage.Hover) -> Void) {
        super.init(model, "pick")
        words("Import from another browser", "Pick the one you use now.", top: 92, size: 46)
        let grid = SetupBrowsers(count: model.sources.count)
        for (i, source) in model.sources.enumerated() {
            add(SetupBrowser(source.name, index: i, at: grid.places[i], step: grid.step, hover: hover) { [weak self] in
                if self?.isTurning() == false { model.bring(from: source) }
            }, delay: 0.06)
        }
        buttons("Cancel", nil, top: 690, order: 2)
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// What of the picked browser comes over, or what has to happen first.
final class ImportBringPage: ImportPageOnStage {
    private var cards: [(kind: ImportCard.Kind, view: SetupPartCard)] = []
    private var box: ImportFileBox?
    private var spinner: NSProgressIndicator?
    private(set) var list: ImportList?

    /// The cards come on the page that waits for them: its words are the same.
    static func name(_ model: ImportFlowModel) -> String {
        let content = SetupBringPage.content(model)
        switch content {
        case .loading, .cards: return "bring \(model.source?.id ?? "") \(model.sidebarLocked)"
        default: return "bring \(model.source?.id ?? "") \(content)"
        }
    }

    init(_ model: ImportFlowModel) {
        super.init(model, Self.name(model))
        let browser = model.source?.name ?? ""
        func words(_ title: String, _ line: String) { self.words(title, line, top: 150, size: 44) }
        switch SetupBringPage.content(model) {
        case .loading, .cards:
            words("What should come over?", "From \(browser) to Pesto, without leaving your Mac.")
            buttons("Back", "Import", top: 456, order: 4)
        case .access:
            words("Let Pesto read \(browser)", "Turn on Pesto in Full Disk Access, then come back.")
            buttons("Back", "Open Settings", top: 290, order: 3)
        case .message(let title, let line):
            words(title, line)
            buttons("Back", nil, top: 290, order: 3)
        case .file:
            let safari = model.source?.kind == .safari
            words(safari ? "Export from Safari" : "Bring your bookmarks",
                  safari ? "In Safari, choose File, then Export Browsing Data to File." : "Any browser can export them as an HTML file.")
            let box = ImportFileBox(model)
            self.box = box
            add(box, order: 3)
            buttons("Back", "Import", top: 456, order: 4)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func refresh() {
        guard isCurrent else { return closeList() }
        switch SetupBringPage.content(model) {
        case .loading where spinner == nil:
            let wheel = NSProgressIndicator(frame: NSRect(x: 624, y: 334, width: 32, height: 32))
            wheel.style = .spinning
            wheel.isDisplayedWhenStopped = false
            wheel.startAnimation(nil)
            spinner = wheel
            // One that is read at once needs no wheel.
            add(wheel, delay: 0.5)
        case .cards(let kinds):
            spinner?.stopAnimation(nil)
            if cards.isEmpty { make(kinds) }
        default: break
        }
        let offer = model.offer
        for (kind, view) in cards { if let card = model.cards.first(where: { $0.kind == kind }) { view.show(card, words: offer?.listWords(kind)) } }
        main?.isEnabled = model.needsFullDiskAccess || !model.parts.isEmpty
        box?.refresh()
        list?.refresh()
    }

    private func make(_ kinds: [ImportCard.Kind]) {
        let model = model
        for (i, kind) in kinds.enumerated() {
            let middle = 640 + (CGFloat(i) - CGFloat(kinds.count - 1) / 2) * 246
            let name = (kind == .spaces ? ImportPart.spaces : kind == .passwords ? .passwords : .extensions).title
            let card = SetupPartCard(kind, name: name, middle: middle, top: 270, height: 160, open: { [weak self] in self?.open(kind) }) {
                if let now = model.cards.first(where: { $0.kind == kind }) { model.flip(now) }
            }
            cards.append((kind, card))
            add(card, order: 2)
        }
    }

    // MARK: The lists

    private func open(_ kind: ImportCard.Kind) {
        guard let card = cards.first(where: { $0.kind == kind })?.view else { return }
        closeList()
        let model = model
        let list = ImportList(under: card.frame, name: card.list.accessibilityLabel() ?? "") {
            switch kind {
            case .spaces:
                let spaces = (model.plan?.spaces ?? []).enumerated().map { i, space in
                    ImportList.Row(title: space.title, detail: "\(space.itemCount) tab\(space.itemCount == 1 ? "" : "s")", isOn: model.pickedSpaces.contains(i)) { model.toggle(space: i) }
                }
                let others = (model.offer?.alongside ?? []).map { row in
                    let on = row.control == .toggle(true)
                    return ImportList.Row(title: row.part.title, detail: row.value, isOn: on) { model.turn(row.part, on: !on) }
                }
                return [spaces, others]
            case .passwords: return [model.profiles.map { p in .init(title: p.name, detail: "", isOn: model.pickedProfiles.contains(p.id)) { model.toggle(profile: p.id) } }]
            case .extensions:
                return [model.extensions.map { e in
                    .init(title: e.name, detail: model.profileNames(of: e)?.joined(separator: ", ") ?? (e.isEnabled ? "" : "Off"), isOn: model.pickedExtensions.contains(e.id)) { model.toggle(extension: e.id) }
                }]
            }
        }
        list.closed = { [weak self, weak card] in
            card?.list.isOpen = false
            self?.list = nil
        }
        card.list.isOpen = true
        self.list = list
        addSubview(list)
        list.appear()
    }
    func closeList() { list?.close() }
}

/// While it comes over, and once it is over.
final class ImportRunPage: ImportPageOnStage {
    private var said: (title: SetupText, line: SetupText)!
    private var popover: NSPopover?

    static func name(_ model: ImportFlowModel) -> String {
        guard let run = model.run, !run.isRunning else { return "running" }
        return "over \(run.failed?.part.rawValue ?? "") \(run.main?.title ?? "")"
    }

    init(_ model: ImportFlowModel) {
        super.init(model, Self.name(model))
        let run = model.run
        said = words(run?.title ?? "", run?.detail ?? "", top: 622, size: 38)
        buttons(run?.leave?.title, run?.main?.title, top: 726, order: 2)
        guard let out = run?.leftOut, !out.isEmpty else { return }
        var link: SetupLink!
        link = SetupLink("Show What Stayed") { [weak self] in
            let p = NSPopover()
            p.behavior = .transient
            p.appearance = NSAppearance(named: .aqua)
            p.contentViewController = NSHostingController(rootView: SkippedList(report: ImportReport(.tabs, skipped: out)))
            p.show(relativeTo: link.bounds, of: link, preferredEdge: .minY)
            self?.popover = p
        }
        link.setFrameOrigin(NSPoint(x: buttonsEnd + 10, y: 728))
        add(link, order: 3)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func refresh() {
        // On its way out it keeps its words.
        guard isCurrent, let run = model.run else { return }
        said.title.text = run.title
        said.line.text = run.detail
    }
}

/// Which of them: a list under a card that stays open while things in it are ticked. A click beside it closes it.
final class ImportList: NSView {
    struct Row { var title: String, detail: String, isOn: Bool, act: () -> Void }

    private final class RowView: PressView {
        var row: Row { didSet { needsDisplay = true } }
        /// The keys are on it.
        var isLit = false { didSet { if isLit != oldValue { needsDisplay = true } } }
        init(_ row: Row, frame: NSRect) {
            self.row = row
            super.init(frame: frame)
        }
        required init?(coder: NSCoder) { fatalError() }
        override var ringCorner: CGFloat { 10 }
        override func draw(_ dirtyRect: NSRect) {
            if hovered || isLit { Draw.box(bounds, corner: 10, SetupArt.shade(0.06)) }
            if row.isOn { SetupArt.stroke(SetupArt.check, 2.6, SetupArt.ink, in: NSRect(x: 12, y: bounds.midY - 8, width: 16, height: 16)) }
            let plain = NSFont.systemFont(ofSize: 14.5), wide = min(Draw.width(row.detail, plain), bounds.width * 0.45)
            Draw.text(row.title, .systemFont(ofSize: 14.5, weight: SetupArt.label), SetupArt.ink, in: NSRect(x: 38, y: 0, width: bounds.width - 38 - 12 - (wide > 0 ? wide + 10 : 0), height: bounds.height))
            Draw.text(row.detail, plain, SetupArt.quiet, in: NSRect(x: bounds.width - 12 - wide, y: 0, width: wide + 1, height: bounds.height), alignment: .right)
        }
        override func press() { row.act() }
        override func accessibilityRole() -> NSAccessibility.Role? { .checkBox }
        override func accessibilityLabel() -> String? { row.detail.isEmpty ? row.title : "\(row.title), \(row.detail)" }
        override func accessibilityValue() -> Any? { row.isOn ? 1 : 0 }
    }

    var closed: () -> Void = {}
    private let rows: () -> [[Row]]
    private let panel = FlippedView(), scroll = NSScrollView(), document = FlippedView()
    private var views: [RowView] = []
    private var lit: Int?
    private static let height: CGFloat = 38, most: CGFloat = 8

    init(under card: NSRect, name: String, rows: @escaping () -> [[Row]]) {
        self.rows = rows
        super.init(frame: NSRect(x: 0, y: 0, width: SetupStage.width, height: SetupStage.height))
        let all = rows().filter { !$0.isEmpty }
        // Room for a second word: a space's tabs, an extension's profiles.
        let font = NSFont.systemFont(ofSize: 14.5, weight: SetupArt.label)
        let wide = all.joined().map { 78 + Draw.width($0.title, font) + (Draw.width($0.detail, font) > 0 ? Draw.width($0.detail, font) + 14 : 0) }.max() ?? 0
        let width = min(360, max(card.width, wide))
        var y: CGFloat = 0
        for (i, group) in all.enumerated() {
            if i > 0 {
                let line = NSView(frame: NSRect(x: 12, y: y + 5, width: width - 36, height: 1))
                line.wantsLayer = true
                line.layer?.backgroundColor = SetupArt.shade(0.09).cgColor
                document.addSubview(line)
                y += 11
            }
            for row in group {
                let view = RowView(row, frame: NSRect(x: 0, y: y, width: width - 12, height: Self.height))
                views.append(view)
                document.addSubview(view)
                y += Self.height
            }
        }
        document.frame = NSRect(x: 0, y: 0, width: width - 12, height: y)
        let high = min(y, Self.height * Self.most + Self.height / 2)
        panel.frame = NSRect(x: card.minX, y: card.maxY - 8, width: width, height: high + 12)
        panel.wantsLayer = true
        panel.layer?.backgroundColor = NSColor.white.cgColor
        panel.layer?.cornerRadius = 16
        panel.layer?.cornerCurve = .continuous
        panel.layer?.borderWidth = 1
        panel.layer?.borderColor = SetupArt.shade(0.09).cgColor
        panel.layer?.masksToBounds = false
        panel.layer?.shadowColor = NSColor(hex: "#1C2C4A").cgColor
        panel.layer?.shadowOpacity = 0.2
        panel.layer?.shadowRadius = 24
        panel.layer?.shadowOffset = CGSize(width: 0, height: 18)
        panel.layer?.shadowPath = CGPath(roundedRect: panel.bounds, cornerWidth: 16, cornerHeight: 16, transform: nil)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = y > high
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.verticalScrollElasticity = y > high ? .allowed : .none
        scroll.automaticallyAdjustsContentInsets = false
        scroll.frame = NSRect(x: 6, y: 6, width: width - 12, height: high)
        scroll.documentView = document
        panel.addSubview(scroll)
        addSubview(panel)
        panel.setAccessibilityElement(true)
        panel.setAccessibilityRole(.group)
        panel.setAccessibilityLabel(name)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { if !panel.frame.contains(convert(event.locationInWindow, from: nil)) { close() } }

    func refresh() { for (view, row) in zip(views, rows().joined()) { view.row = row } }

    func appear() {
        guard let layer = panel.layer else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        (fade.fromValue, fade.toValue, fade.duration) = (0, 1, 0.16)
        layer.add(fade, forKey: "appear")
        guard !ReduceMotion.isOn else { return }
        // Out of the words that opened it, at its top left: a view's layer turns about its corner.
        let grow = CASpringAnimation(keyPath: "transform")
        let from = CATransform3DTranslate(CATransform3DMakeScale(0.96, 0.96, 1), 1.6, 0, 0)
        (grow.fromValue, grow.toValue) = (NSValue(caTransform3D: from), NSValue(caTransform3D: CATransform3DIdentity))
        (grow.mass, grow.stiffness, grow.damping) = (1, 580, 48)
        grow.duration = grow.settlingDuration
        layer.add(grow, forKey: "grow")
    }
    func close() {
        guard superview != nil else { return }
        removeFromSuperview()
        closed()
    }

    // MARK: Keys

    func move(_ by: Int) {
        lit.map { views[$0].isLit = false }
        let to = lit.map { ($0 + by + views.count) % views.count } ?? (by > 0 ? 0 : views.count - 1)
        lit = to
        views[to].isLit = true
        views[to].scrollToVisible(views[to].bounds)
        NSAccessibility.post(element: views[to], notification: .focusedUIElementChanged)
    }
    /// Ticks the one the keys are on; false when they are on none.
    func tick() -> Bool {
        guard let lit else { return false }
        views[lit].press()
        return true
    }
}
