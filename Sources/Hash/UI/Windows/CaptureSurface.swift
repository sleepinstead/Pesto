import AppKit
import HashCore

/// The glass at the page's bottom that turns from Capture's stickers into a hint and into what can be done with the picture.
final class CaptureSurface: NSView {
    /// Pressed: a way to take the page, something for the picture, or a step back.
    var onMode: (CaptureMode) -> Void = { _ in }, onHover: (CaptureMode) -> Void = { _ in }
    var onAction: (CaptureBar.Action) -> Void = { _ in }, onBack: () -> Void = {}

    static let button = ButtonSize(height: 34, padding: 12, font: 13, icon: 15, gap: 10, corner: 10)

    private let ground = GlassGround(corner: CaptureBar.corner)
    private var faces: [CaptureStage.Face: Face] = [:]
    private(set) var stickers: [CaptureStickerView] = []
    private var hint: Words?
    private(set) var face: CaptureStage.Face?
    private(set) var buttons: [(action: CaptureBar.Action, view: FlatButton)] = []

    /// One thing the surface holds, at its own size in the surface's middle; its pieces come in one after another.
    private final class Face: NSView {
        let items: [NSView]
        init(size: CGSize, items: [NSView], rest: [NSView] = []) {
            self.items = items
            super.init(frame: NSRect(origin: .zero, size: size))
            wantsLayer = true
            for view in items + rest {
                view.wantsLayer = true
                addSubview(view)
            }
        }
        required init?(coder: NSCoder) { fatalError() }
        override var isFlipped: Bool { true }
    }

    /// The hint's words.
    private final class Words: NSView {
        static let font = NSFont.systemFont(ofSize: 13, weight: .medium)
        var text: String { didSet { if text != oldValue { needsDisplay = true } } }
        init(_ text: String) {
            self.text = text
            super.init(frame: NSRect(x: 0, y: 0, width: Draw.width(text, Self.font) + 2, height: CaptureSurface.button.height))
        }
        required init?(coder: NSCoder) { fatalError() }
        override var isFlipped: Bool { true }
        override func draw(_ dirtyRect: NSRect) { Draw.text(text, Self.font, NSColor(DialogPalette.of(effectiveAppearance).title), in: bounds) }
        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .staticText }
        override func accessibilityValue() -> Any? { text }
    }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.28
        layer?.shadowRadius = 16
        layer?.shadowOffset = CGSize(width: 0, height: 6)
        addSubview(ground)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Capture")
        isHidden = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    /// Only what it holds now can be pressed, and a press beside a button stays in it.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, frame.contains(point), let superview else { return nil }
        guard let face, let view = faces[face], view.alphaValue > 0.3 else { return self }
        let inFace = view.convert(point, from: superview)
        return view.items.first { $0.frame.contains(inFace) }.flatMap { $0 is PressView ? $0 : nil } ?? self
    }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}

    // MARK: What it holds

    /// Makes `face` for a page `width` wide and says how big it is and how many pieces come in.
    func hold(_ face: CaptureStage.Face?, in width: CGFloat, rows: [[CaptureBar.Button]] = []) -> (size: CGSize, items: Int) {
        self.face = face
        guard let face else { return (.zero, 0) }
        faces[face]?.removeFromSuperview()
        let new: Face
        switch face {
        case .pick: new = pick(width)
        case .hint: new = words(CaptureBar.hint, in: width)
        case .working: new = words(CaptureBar.working, in: width)
        case .done: new = done(rows, width)
        }
        new.alphaValue = 0
        faces[face] = new
        addSubview(new)
        return (new.frame.size, new.items.count)
    }

    private func pick(_ width: CGFloat) -> Face {
        let cell = CaptureBar.stickers(in: width), p = CaptureBar.padding
        stickers = CaptureMode.allCases.enumerated().map { i, mode in
            let view = CaptureStickerView(mode) { [weak self] in self?.onMode(mode) }
            view.onHover = { [weak self] in self?.onHover(mode) }
            view.frame = NSRect(x: p + CGFloat(i) * (cell.width + CaptureBar.stickerGap), y: p, width: cell.width, height: cell.height)
            return view
        }
        return Face(size: CGSize(width: 3 * cell.width + 2 * CaptureBar.stickerGap + 2 * p, height: cell.height + 2 * p), items: stickers)
    }

    private func words(_ text: String, in width: CGFloat) -> Face {
        let words = Words(text), back = FlatButton("Back", key: "esc", size: Self.button) { [weak self] in self?.onBack() }, p = CaptureBar.padding
        hint = words
        words.setFrameSize(NSSize(width: min(words.frame.width, width - back.frame.width - 60), height: words.frame.height))
        words.setFrameOrigin(NSPoint(x: p + 12, y: p))
        back.setFrameOrigin(NSPoint(x: words.frame.maxX + 16, y: p))
        return Face(size: CGSize(width: back.frame.maxX + p, height: Self.button.height + 2 * p), items: [words, back])
    }

    private func done(_ rows: [[CaptureBar.Button]], _ width: CGFloat) -> Face {
        func make(keys: Bool) -> [[FlatButton]] {
            rows.map { row in
                row.map { b in
                    FlatButton(b.title, key: keys ? b.key : "", kind: b.action == .copy ? .main : .grey, size: Self.button) { [weak self] in self?.onAction(b.action) }
                }
            }
        }
        var views = make(keys: true)
        let plain = make(keys: false)
        let layout = CaptureBar.layout(views.map { $0.map(\.frame.width) }, plain: plain.map { $0.map(\.frame.width) }, height: Self.button.height, in: width)
        if !layout.showsKeys { views = plain }
        for (row, frames) in zip(views, layout.frames) { for (view, frame) in zip(row, frames) { view.frame = frame } }
        buttons = zip(rows.flatMap { $0 }.map(\.action), views.flatMap { $0 }).map { ($0, $1) }
        let line = layout.divider.map { frame -> NSView in
            let view = Line()
            view.frame = frame
            return view
        }
        return Face(size: layout.size, items: views.flatMap { $0 }, rest: line.map { [$0] } ?? [])
    }

    private final class Line: NSView {
        override var wantsUpdateLayer: Bool { true }
        override func updateLayer() {
            let palette = DialogPalette.of(effectiveAppearance)
            layer?.backgroundColor = NSColor(palette.ink, alpha: palette.lineOpacity * 1.4).cgColor
        }
    }

    /// Without an element under the pointer there is nothing to click.
    func say(_ text: String) { if face == .hint { hint?.text = text } }

    func light(_ mode: CaptureMode?) { for view in stickers { view.picked = view.mode == mode } }

    // MARK: Motion

    /// Everything as the stage has it now.
    func pose(_ stage: CaptureStage) {
        let shows = min(1, max(0, stage[.surface]))
        isHidden = shows < 0.01
        alphaValue = shows
        frame = stage.surface
        ground.frame = bounds
        layer?.shadowPath = CGPath(roundedRect: bounds, cornerWidth: min(CaptureBar.corner, bounds.width / 2), cornerHeight: min(CaptureBar.corner, bounds.height / 2), transform: nil)
        turn(self, scale: stage[.grow])
        for (name, view) in faces {
            let alpha = min(1, max(0, stage[.face(name)]))
            if alpha < 0.01, name != face {
                view.removeFromSuperview()
                faces[name] = nil
                continue
            }
            view.alphaValue = alpha
            view.setFrameOrigin(NSPoint(x: (bounds.width - view.frame.width) / 2, y: (bounds.height - view.frame.height) / 2))
            for (i, item) in view.items.enumerated() {
                let a = stage[.item(name, i)]
                if name == .pick { turn(item, y: (1 - a) * 40, degrees: (1 - a) * Double(i - 1) * 30, scale: max(0.001, a)) }
                else { turn(item, y: (1 - a) * 18, scale: max(0.001, 0.5 + a * 0.5)) }
            }
        }
    }

    /// About its middle, for the eye only: it is pressed where it stands in the end.
    private func turn(_ view: NSView, y: CGFloat = 0, degrees: Double = 0, scale: CGFloat) {
        guard let layer = view.layer else { return }
        guard y != 0 || degrees != 0 || scale != 1 else {
            if !CATransform3DIsIdentity(layer.transform) { layer.transform = CATransform3DIdentity }
            return
        }
        let mid = CGPoint(x: view.bounds.width * (0.5 - layer.anchorPoint.x), y: view.bounds.height * (0.5 - layer.anchorPoint.y))
        var t = CATransform3DMakeTranslation(mid.x, mid.y + y, 0)
        t = CATransform3DRotate(t, degrees * .pi / 180, 0, 0, 1)
        t = CATransform3DScale(t, scale, scale, 1)
        layer.transform = CATransform3DTranslate(t, -mid.x, -mid.y, 0)
    }
}
