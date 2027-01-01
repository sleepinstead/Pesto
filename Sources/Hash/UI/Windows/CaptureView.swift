import AppKit
import HashEngine
import HashCore

/// What the pointer and the keys do in Capture: a part of the page is taken with a click, an area with a drag, the visible page
/// or all of it with their stickers, and then the picture is copied, saved, sent, drawn on or put back.
@MainActor
final class CaptureView: CaptureScene {
    /// Where it stands: the stickers and the page to choose from; an area only; Full Page on its way (the number says which);
    /// and a picture taken, from an area or not.
    private enum Step: Equatable { case pick, area, working(Int), done(area: Bool) }

    var finish: ((CaptureOverlay.Action?, Data?) -> Void)?
    /// Settings has downloads ask where to go.
    var asksWhereToSave = false
    private var step = Step.pick
    private var drag: (start: CGPoint, element: CGRect?)?
    /// The page as shown: taken again while it scrolls under the mode (bug-195).
    private var shot: CGImage
    private weak var browser: HashBrowser?
    private let scale: CGFloat
    /// The area the capture holds (page points), once taken.
    private(set) var takenRect: CGRect?
    /// The sticker that is lit.
    private var lit: CaptureMode?
    private var tries = 0

    /// The capture as the buttons take it: what was taken, or that with what the editor put on it (bug-851).
    private var capturedImage: CGImage?
    private var capturedPNG: Data?
    /// Keep the original pixels, objects and undo history for Edit again. Only an open editor takes keys.
    private var retainedEditor: (any CaptureEditing)?
    var editor: (any CaptureEditing)? { retainedEditor?.superview == nil ? nil : retainedEditor }

    // The picker: one question at a time, the latest point waiting.
    private var element: CGRect?
    private var probing = false
    private var pendingProbe: CGPoint?
    private var pointer: CGPoint?

    // Scrolling under the mode (bug-195): the page's devicePixelRatio (its zoom times the display's
    // scale), and one new picture at a time, the latest wish waiting.
    private var pageRatio: CGFloat?
    private var refreshing = false
    private var refreshAgain = false
    private var settleRefresh: DispatchWorkItem?

    /// While a choice made for the picture is being carried out, losing the keys isn't a cancel.
    private(set) var isSettled = true
    private var ended = false

    init(frame: NSRect, pixels: CapturePixels, browser: HashBrowser, scale: CGFloat) {
        shot = pixels.image
        self.browser = browser
        self.scale = scale
        super.init(frame: frame, pixels: pixels)
        surface.onHover = { [weak self] in self?.light($0) }
        surface.onMode = { [weak self] in self?.choose($0) }
        surface.onAction = { [weak self] in self?.run($0) }
        surface.onBack = { [weak self] in self?.back() }
    }
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func start() {
        deeper = NSEvent.modifierFlags.contains(.option)
        browser?.evaluate(inIsolatedWorld: PageScript.world, params: #"{"expression":"devicePixelRatio","returnByValue":true}"#) { [weak self] result, _ in
            let ratio = result.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
                .flatMap { ($0["result"] as? [String: Any])?["value"] as? Double }
            DispatchQueue.main.async { if let ratio, ratio > 0 { self?.pageRatio = ratio } }
        }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect, .cursorUpdate, .mouseEnteredAndExited], owner: self))
        turn(to: .pick)
        if let p = window?.mouseLocationOutsideOfEventStream, bounds.contains(convert(p, from: nil)) {
            pointerMoved(to: convert(p, from: nil))
        }
        updateCursor()
    }

    func stop() {
        ended = true
        tries += 1
        discardEditor()
        settleRefresh?.cancel()
        settleRefresh = nil
    }

    private var isChoosing: Bool { (step == .pick || step == .area) && drag == nil }
    private func overSurface(_ p: CGPoint) -> Bool { surface.face != nil && !surface.isHidden && surface.frame.contains(p) }

    // MARK: Steps

    /// The keys come back from a sticker or a button that is on its way out (macOS's keyboard navigation puts them there):
    /// once it is gone they would go to the window, and Escape would do nothing.
    override func turn(to face: CaptureStage.Face?, rows: [[CaptureBar.Button]] = [], after delay: Double = 0) {
        if let window, let view = window.firstResponder as? NSView, view.isDescendant(of: surface) { window.makeFirstResponder(self) }
        super.turn(to: face, rows: rows, after: delay)
    }

    /// The pointer or an arrow is on a sticker: the page shows what it would take.
    private func light(_ mode: CaptureMode?) {
        guard step == .pick, drag == nil, mode != lit else { return }
        lit = mode
        surface.light(mode)
        guard let mode else { return }
        forgetElement()
        move { $0.preview(mode, now: $1) }
    }

    private func choose(_ mode: CaptureMode) {
        guard step == .pick else { return }
        light(mode)
        switch mode {
        case .area: pickArea()
        case .page: take(bounds, area: false)
        case .full: takeFullPage()
        }
        updateCursor()
    }

    /// The stickers are out of the way, and the whole page is there to draw on.
    private func pickArea() {
        step = .area
        lit = nil
        takenRect = nil
        turn(to: .hint)
        move { $0.lose(now: $1) }
        if let window, case let p = convert(window.mouseLocationOutsideOfEventStream, from: nil), bounds.contains(p), !overSurface(p) { pointerMoved(to: p) }
    }

    private func pickAgain() {
        step = .pick
        lit = nil
        takenRect = nil
        surface.light(nil)
        turn(to: .pick)
    }

    /// Nothing came of a drag: what there was to choose from is back.
    private func chooseOn() {
        turn(to: step == .area ? .hint : .pick)
        light(nil)
        forgetElement()
    }

    /// One step back: from the picture to the page it was taken from, from an area to the stickers, and out.
    func back() {
        guard editor == nil else { return }
        if drag != nil {
            // The area being drawn, and not what came before it.
            drag = nil
            chooseOn()
            move { $0.lose(now: $1) }
            updateCursor()
            return
        }
        switch step {
        case .pick: finish?(nil, nil)
        case .area:
            forgetElement()
            pickAgain()
            move { $0.lose(now: $1) }
        case .working:
            tries += 1
            pickAgain()
            move { $0.putBack(now: $1) }
        case .done(let area):
            discardEditor()
            capturedImage = nil
            capturedPNG = nil
            move { $0.putBack(now: $1) }
            if area { pickArea() } else { pickAgain() }
            // The page may have moved on meanwhile.
            refreshShot()
        }
        updateCursor()
    }

    // MARK: Pointer

    override func cursorUpdate(with event: NSEvent) { updateCursor() }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        guard editor == nil else { return }
        if overSurface(p) {
            if isChoosing { forgetElement() }
            NSCursor.arrow.set()
            return
        }
        if isChoosing {
            deeper = event.modifierFlags.contains(.option)
            light(nil)
            pointerMoved(to: p)
        }
        updateCursor()
    }

    override func mouseExited(with event: NSEvent) {
        guard isChoosing else { return }
        if lit != nil {
            // Straight off a sticker and out of the page.
            light(nil)
            move { $0.lose(now: $1) }
        }
        guard pointer != nil else { return }
        pointer = nil
        stack = nil
        setElement(nil)
    }

    private func pointerMoved(to p: CGPoint) {
        guard !overSurface(p) else { return }
        // Off a sticker or new on the page: grey, until there is something to take.
        if pointer == nil, element == nil { move { $0.lose(now: $1) } }
        pointer = p
        probe(p)
    }

    /// The pointer is not on the page any more.
    private func forgetElement() {
        pointer = nil
        stack = nil
        element = nil
    }

    private func updateCursor() {
        guard editor == nil else { return }
        if drag != nil { CaptureCursors.cross.set() }
        else if isChoosing, pointer != nil { (element == nil ? CaptureCursors.cross : CaptureCursors.camera).set() }
        else { NSCursor.arrow.set() }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        switch step {
        case .working: return
        case .done:
            // The second click of a double-click, or one before the picture is there, is not meant for it.
            guard event.clickCount < 2, stage.isWhole, !stage.hanging.contains(p) else { return }
            // A press beside the picture starts over, from this press.
            discardEditor()
            capturedImage = nil
            capturedPNG = nil
            move { $0.dropPicture(now: $1) }
            step = .area
            takenRect = nil
            element = nil
        case .pick, .area: break
        }
        drag = (p, element)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag else { return }
        let p = convert(event.locationInWindow, from: nil)
        guard ContentCapture.isDrag(from: drag.start, to: p) || drag.element == nil else { return }
        self.drag?.element = nil
        element = nil
        // Nothing lies over the page while an area is drawn on it.
        turn(to: nil)
        let r = ContentCapture.selection(from: drag.start, to: p, in: bounds)
        if r.isEmpty { move { $0.lose(now: $1) } } else { move { $0.drag(to: r, now: $1) } }
        CaptureCursors.cross.set()
    }

    override func mouseUp(with event: NSEvent) {
        guard let drag else { return }
        self.drag = nil
        let p = convert(event.locationInWindow, from: nil)
        if let clicked = drag.element, !ContentCapture.isDrag(from: drag.start, to: p) {
            take(clicked, area: step == .area)
            return
        }
        let r = ContentCapture.selection(from: drag.start, to: p, in: bounds)
        if ContentCapture.isCapturable(r) {
            take(r, area: step == .area)
        } else {
            // Too thin to be meant.
            chooseOn()
            pointerMoved(to: p)
            updateCursor()
        }
    }

    // MARK: Scrolling

    /// Arc scrolls the page under the mode: the wheel goes to the page, as a wheel over it would,
    /// and the picture is taken again as it moves (bug-195). Not while dragging or once captured.
    override func scrollWheel(with event: NSEvent) {
        guard isChoosing, let browser, browser.isCreated, !browser.isClosed else { return }
        let p = convert(event.locationInWindow, from: nil)
        // Points to CSS pixels: the page's zoom is its devicePixelRatio over the display's scale.
        let css = scale / (pageRatio ?? scale)
        // A wheel's lines are Chrome's 40 px each; a trackpad's deltas are points.
        let line: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 40
        let dx = -event.scrollingDeltaX * line * css, dy = -event.scrollingDeltaY * line * css
        guard dx != 0 || dy != 0 else { return }
        let params: [String: Any] = ["type": "mouseWheel", "x": p.x * css, "y": p.y * css, "deltaX": dx, "deltaY": dy, "pointerType": "mouse"]
        guard let json = (try? JSONSerialization.data(withJSONObject: params)).flatMap({ String(data: $0, encoding: .utf8) }) else { return }
        browser.sendDevToolsMethod("Input.dispatchMouseEvent", params: json) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refreshShot() }
        }
        // Smooth scrolling and momentum keep the page moving after the last event.
        settleRefresh?.cancel()
        let settle = DispatchWorkItem { [weak self] in self?.refreshShot() }
        settleRefresh = settle
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: settle)
    }

    /// A new picture of the page for the grey page, the frame and the capture.
    private func refreshShot() {
        guard let browser, browser.isCreated, !browser.isClosed, isChoosing, !ended else { return }
        if refreshing { refreshAgain = true; return }
        refreshing = true
        browser.captureScreenshot(params: #"{"format":"png","captureBeyondViewport":false,"optimizeForSpeed":true}"#) { [weak self] shot, _ in
            CapturePixels.prepare(shot) { [weak self] pixels in
                guard let self else { return }
                self.refreshing = false
                if self.isChoosing, !self.ended, let pixels {
                    self.shot = pixels.image
                    self.show(pixels)
                    // What is under the pointer moved with the page.
                    if let pointer = self.pointer { self.probe(pointer) }
                }
                if self.refreshAgain {
                    self.refreshAgain = false
                    self.refreshShot()
                }
            }
        }
    }

    // MARK: Keys

    override func keyDown(with event: NSEvent) {
        if editor != nil { return }
        if event.keyCode == 53 { back(); return }
        if step == .pick, drag == nil, event.modifierFlags.isDisjoint(with: [.command, .control, .option]) {
            if let mode = Shortcut.press(event).flatMap(CaptureMode.forKey) { choose(mode); return }
            switch event.keyCode {
            case 123, 124: light(lit?.next(event.keyCode == 124 ? 1 : -1) ?? (event.keyCode == 124 ? .area : .full)); return
            case 36, 76: choose(lit ?? .page); return
            default: break
            }
        }
        if case .done = step, let action = action(event) { run(action); return }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) { back() }

    private func action(_ event: NSEvent) -> CaptureBar.Action? {
        Shortcut.press(event).flatMap { CaptureBar.action(for: $0, typable: KeyboardLayoutCharacters.types) }
    }

    /// Any other shortcut (a new tab, another space) ends the mode before the menu bar runs it; the
    /// capture shortcut is left to the menu bar, which closes the mode itself.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // The editor's sheet keeps ⌘Z, ⌘C, ⌘V and the rest for what is drawn on the capture.
        if editor != nil { return super.performKeyEquivalent(with: event) }
        guard !ended, event.modifierFlags.contains(.command) else { return false }
        // With a picture taken, the buttons' keys are its.
        if case .done = step, let action = action(event) { run(action); return true }
        if KeyBindingRegistry.shared.action(for: event)?.id != "capturePage" { finish?(nil, nil) }
        return false
    }

    // MARK: The element under the pointer

    private func probe(_ p: CGPoint) {
        guard let browser, browser.isCreated, !browser.isClosed else { return }
        if probing { pendingProbe = p; return }
        probing = true
        let script = ContentCapture.pickerScript(x: p.x * scale, y: p.y * scale)
        let params = (try? JSONSerialization.data(withJSONObject: ["expression": script, "returnByValue": true]))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        browser.evaluate(inIsolatedWorld: PageScript.world, params: params) { [weak self] result, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.probing = false
                let stack = result.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
                    .flatMap { ($0["result"] as? [String: Any])?["value"] as? [String: Any] }
                    .flatMap(ContentCapture.pickerStack(from:))
                if let next = self.pendingProbe {
                    self.pendingProbe = nil
                    self.probe(next)
                }
                // Only while the pointer is still choosing, and only if it is still over this answer's point.
                guard self.isChoosing, !self.ended, self.pointer != nil else { return }
                self.stack = stack
                self.pickElement()
            }
        }
    }

    /// What the page last said is under the pointer, so ⌥ can choose again without asking it.
    private var stack: ContentCapture.PickerStack?
    /// ⌥ held, as the last event said: the element right under the pointer instead of Arc's choice (bug-451).
    private var deeper = false
    var pickedElement: CGRect? { element }

    private func pickElement() {
        let rect = stack.flatMap { ContentCapture.elementRect(ContentCapture.choose(in: $0, deeper: deeper), scale: scale, pageBounds: bounds) }
        if let rect, let ptr = pointer, !rect.insetBy(dx: -2, dy: -2).contains(ptr) { return }
        setElement(rect)
    }

    override func flagsChanged(with event: NSEvent) {
        let held = event.modifierFlags.contains(.option)
        if held != deeper {
            deeper = held
            if isChoosing, pointer != nil { pickElement() }
        }
        super.flagsChanged(with: event)
    }

    private func setElement(_ rect: CGRect?) {
        guard rect != element else { return }
        element = rect
        surface.say(rect == nil ? CaptureBar.dragHint : CaptureBar.hint)
        if let rect { move { $0.aim(at: ContentCapture.clearArea(element: rect), now: $1) } } else { move { $0.lose(now: $1) } }
        updateCursor()
    }

    // MARK: Taking it

    private var canEdit = true
    private var rows: [[CaptureBar.Button]] { CaptureBar.buttons(asks: asksWhereToSave, canEdit: canEdit) }

    /// `rect` of the page as it shows. `area`: it came from Selected Area, where Retake goes back to.
    private func take(_ rect: CGRect, area: Bool) {
        let px = ContentCapture.pixelRect(for: rect, pageSize: bounds.size, imageSize: CGSize(width: shot.width, height: shot.height))
        guard let cropped = shot.cropping(to: px), let png = Self.png(cropped) else { finish?(nil, nil); return }
        canEdit = true
        took(cropped, png: png, area: area)
        takenRect = rect
        setPicture(cropped)
        let bar = hang(after: rect == bounds ? 0.4 : 0.2)
        move { $0.take(rect, bar: bar, now: $1) }
        CaptureSound.play()
    }

    /// Capture Image… (a page's context menu, Arc's): `rect`, an image on the page, is taken at once.
    func lift(_ rect: CGRect) { take(rect, area: false) }

    /// The buttons, and how high they are.
    private func hang(after delay: Double) -> CGFloat {
        turn(to: .done, rows: rows, after: delay)
        return stage.end(.height)
    }

    private func took(_ image: CGImage, png: Data, area: Bool) {
        discardEditor()
        capturedImage = image
        capturedPNG = png
        step = .done(area: area)
        drag = nil
        lit = nil
        surface.light(nil)
        forgetElement()
        NSCursor.arrow.set()
    }

    /// All of the page, beyond what shows. A long one takes a moment, which the surface says.
    private func takeFullPage() {
        guard let browser, browser.isCreated, !browser.isClosed else { return }
        tries += 1
        let this = tries
        step = .working(this)
        turn(to: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.step == .working(this), !self.ended else { return }
            self.turn(to: .working)
        }
        browser.captureWholePage { [weak self] taken, error in
            guard let self, self.step == .working(this), !self.ended else { return }
            CaptureWholePage.prepare(taken, screen: self.bounds.size) { [weak self] page in
                guard let self, self.step == .working(this), !self.ended else { return }
                guard let page else {
                    NSLog("Hash: full page capture failed: %@", error ?? "no data")
                    self.onFailure?()
                    self.back()
                    return
                }
                self.canEdit = CaptureEditorLayout.keepsShape(pixels: CGSize(width: page.image.width, height: page.image.height), in: self.bounds.size)
                self.took(page.image, png: page.png, area: false)
                self.takenRect = nil
                self.setPage(page)
                self.turn(to: nil)
                let bar = self.hang(after: CaptureStage.fullTime(page.heights.count) + 0.2)
                self.move { $0.takeFull(page.heights, bar: bar, now: $1) }
                CaptureSound.play()
            }
        }
    }
    /// The page gave no picture.
    var onFailure: (() -> Void)?

    // MARK: What happens with it

    func run(_ action: CaptureBar.Action) {
        guard case .done = step, !ended, editor == nil else { return }
        switch action {
        case .retake: back()
        case .edit:
            guard canEdit else { return }
            move { $0.makeWhole(now: $1) }
            openEditor()
        case .copy, .save, .message:
            guard let png = capturedPNG else { return }
            isSettled = false
            move { $0.makeWhole(now: $1) }
            finish?(action, png)
        }
    }

    // MARK: Edit (bug-851)

    private func discardEditor() {
        retainedEditor?.discard()
        retainedEditor = nil
    }

    /// Arc's Edit row: the capture opens in Arc's image editor over the page; a click on the dark page around it
    /// brings the capture back, with what was drawn, and the buttons stay to copy, save or send it.
    private func openEditor() {
        guard editor == nil, let image = capturedImage, let e = retainedEditor ?? CaptureEditors.make(bounds, image) else { return }
        retainedEditor = e
        e.frame = bounds
        e.autoresizingMask = [.width, .height]
        e.onDone = { [weak self] edited in self?.edited(edited) }
        addSubview(e)
        // Its buttons would show under the sheet.
        turn(to: nil)
        e.layoutSubtreeIfNeeded()
        e.focus()
    }

    private func edited(_ image: CGImage) {
        turn(to: .done, rows: rows)
        guard image !== capturedImage, let png = Self.png(image) else { window?.makeFirstResponder(self); return }
        capturedImage = image
        capturedPNG = png
        setPicture(image)
        window?.makeFirstResponder(self)
    }

    static func png(_ image: CGImage) -> Data? { CapturePixels.png(image) }

    func debugMenu(run title: String?) -> String {
        guard case .done = step else { return "no menu" }
        if let title {
            DispatchQueue.main.async { [weak self] in
                guard let button = self?.surface.buttons.first(where: { $0.view.title == title }) else { HashLog.note("capture menu: no row \(title)"); return }
                button.view.press()
            }
        }
        return "rows=" + rows.map { $0.map(\.title).joined(separator: "|") }.joined(separator: "|—|")
    }
}
