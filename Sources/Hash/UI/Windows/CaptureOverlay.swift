import AppKit
import AudioToolbox
import CoreImage
import HashEngine
import QuartzCore
import os
import UniformTypeIdentifiers

/// Capture (⇧⌘2, the camera in the Site Control Center). Three stickers at the page's bottom offer an area, the visible page and
/// the full page. The page turns grey round a white frame that jumps to the part under the pointer; a click takes that, a drag an
/// area. What was taken jumps out of the page, and the stickers turn into what can be done with it.
///
/// Hash draws all of it over a picture of the page taken as the mode starts (Chromium's own
/// Page.captureScreenshot), in a panel over the page, so the page itself is never touched and the
/// capture is exactly what was on screen. Decisions are in HashCore: ContentCapture (the element under the pointer),
/// CaptureStage (what moves where) and CaptureBar (the surface below).
@MainActor
final class CaptureOverlay {
    typealias Action = CaptureBar.Action

    /// Set by the tests: a test copy runs behind other windows, where its panel
    /// can lose the keys as it opens, which would end the mode before the menu is read.
    var staysWithoutKeys = false
    /// Settings has downloads ask where to go: Save says so, and the picture doesn't fly to the downloads button.
    var asksWhereToSave: Bool { get { view.asksWhereToSave } set { view.asksWhereToSave = newValue } }
    /// The middle of the downloads button on screen, where a saved picture goes.
    var downloads: () -> NSPoint? = { nil }

    private let panel: CapturePanel
    private let view: CaptureView
    private weak var parent: NSWindow?
    private var closed = false
    /// Called once, when the overlay goes away; with the action and the capture's PNG if one was chosen.
    var onFinish: ((Action?, Data?) -> Void)?
    /// The full page gave no picture; the mode goes on.
    var onFailure: (() -> Void)? { get { view.onFailure } set { view.onFailure = newValue } }

    /// How many overlays were built and the longest the main thread spent building one, for
    /// For tests (the easel test keeps it under a frame's worth of stall).
    private(set) static var built = (count: 0, slowest: 0.0)

    static func noteBuilt(seconds: Double) {
        built = (built.count + 1, max(built.slowest, seconds))
    }

    /// `pageRect`: the page on screen; `pixels`: the page's pixels, top-left first, and their grey copy.
    init(over window: NSWindow, pageRect: NSRect, pixels: CapturePixels, browser: HashBrowser) {
        parent = window
        panel = CapturePanel(contentRect: pageRect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        view = CaptureView(frame: NSRect(origin: .zero, size: pageRect.size), pixels: pixels, browser: browser, scale: window.backingScaleFactor)
        panel.contentView = view
        view.finish = { [weak self] action, png in self?.finish(action, png) }
        panel.onResignKey = { [weak self] in
            // Another window took the keys (the sidebar, another app): the mode ends, as in Arc.
            // Not while the editor is open: its Image tool's file picker takes them (bug-851).
            guard let self, !self.closed, self.view.isSettled, self.view.editor == nil, !self.staysWithoutKeys else { return }
            HashLog.note("capture: another window took the keys, the mode ends")
            self.finish(nil, nil)
        }
        window.addChildWindow(panel, ordered: .above)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(view)
        view.start()
    }

    var isOpen: Bool { !closed }
    var parentWindow: NSWindow? { parent }

    /// At once: the page under it goes too. `fades`: the page stays, and its colours come back.
    func close(fades: Bool = false) { finish(nil, nil, fades: fades) }

    /// Capture Image…: takes the image at `rect` (page points) straight away (CaptureView.lift).
    func lift(_ rect: CGRect) { view.lift(rect) }

    /// What was captured, in page points from the page's top left; nil for a full page.
    var takenRect: CGRect? { view.takenRect }
    /// The element a click would take now, in page points (the harness reads it).
    var pickedElement: CGRect? { view.pickedElement }
    /// For tests: what can be done with the picture, then `run` is chosen.
    func debugMenu(run: String?) -> String { view.debugMenu(run: run) }
    /// The capture editor, while it is open (bug-851).
    var editor: (any CaptureEditing)? { view.editor }

    private func finish(_ action: Action?, _ png: Data?, fades: Bool = true) {
        guard !closed else { return }
        closed = true
        view.stop()
        if panel.firstResponder !== view { panel.makeFirstResponder(view) }
        if fades { CaptureFarewell.show(view, of: panel, over: parent, sending: asksWhereToSave && action == .save ? nil : action, downloads: downloads()) }
        parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        NSCursor.arrow.set()
        onFinish?(action, png)
        onFinish = nil
    }
}

/// The last moments of a capture that has ended: its view in a window nobody can click, over the whole browser window, so the
/// picture can fly out of the page while the page has its colours back and can be used.
@MainActor
enum CaptureFarewell {
    /// Held while they fly.
    private static var windows: [NSPanel] = []

    static func show(_ view: CaptureView, of panel: NSWindow, over parent: NSWindow?, sending action: CaptureBar.Action?, downloads: NSPoint?) {
        guard let parent, parent.isVisible, panel.isVisible else { return }
        let page = panel.frame, all = parent.frame.union(page)
        let window = NSPanel(contentRect: all, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        let ground = NSView(frame: NSRect(origin: .zero, size: all.size))
        ground.wantsLayer = true
        window.contentView = ground
        windows.append(window)
        parent.addChildWindow(window, ordered: .above)
        panel.contentView = view.standIn()
        view.frame = NSRect(x: page.minX - all.minX, y: page.minY - all.minY, width: page.width, height: page.height)
        ground.addSubview(view)
        // In the page's points, down from its top left.
        func here(_ p: NSPoint) -> CGPoint { CGPoint(x: p.x - page.minX, y: page.maxY - p.y) }
        view.onRest = { [weak window] in
            guard let window else { return }
            window.parent?.removeChildWindow(window)
            window.orderOut(nil)
            windows.removeAll { $0 === window }
        }
        view.move { stage, now in
            switch action {
            case .copy: stage.send(.copy, to: CGPoint(x: page.width / 2, y: 0), now: now)
            case .save: stage.send(.save, to: here(downloads ?? NSPoint(x: parent.frame.minX + 30, y: parent.frame.minY + 30)), now: now)
            case .message: stage.send(.message, to: here(NSPoint(x: parent.frame.maxX + 500, y: parent.frame.maxY + 300)), now: now)
            case .edit, .retake, nil: stage.close(now: now)
            }
        }
        // Up before the panel under it goes, or the page would flash between them.
        window.orderFront(nil)
        CATransaction.flush()
    }

    /// The downloads button takes the picture: it gives under it and comes back.
    static func bump(_ view: NSView) {
        guard !ReduceMotion.isOn, view.window != nil else { return }
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        let mid = CGPoint(x: view.bounds.width * (0.5 - layer.anchorPoint.x), y: view.bounds.height * (0.5 - layer.anchorPoint.y))
        var pressed = CATransform3DMakeTranslation(mid.x, mid.y + (view.superview?.isFlipped == true ? 7 : -7), 0)
        pressed = CATransform3DScale(pressed, 1.3, 0.65, 1)
        pressed = CATransform3DTranslate(pressed, -mid.x, -mid.y, 0)
        let down = CABasicAnimation(keyPath: "transform")
        down.toValue = pressed
        down.duration = 0.08
        down.fillMode = .forwards
        let up = CASpringAnimation(keyPath: "transform")
        up.fromValue = pressed
        up.toValue = CATransform3DIdentity
        up.beginTime = 0.08
        // Response 0.5 s, damping 0.24.
        (up.mass, up.stiffness, up.damping) = (1, 158, 6)
        up.duration = 1.2
        let both = CAAnimationGroup()
        both.animations = [down, up]
        both.duration = 1.3
        layer.add(both, forKey: "bump")
    }
}

final class CapturePanel: NSPanel {
    var onResignKey: (() -> Void)?

    override init(contentRect: NSRect, styleMask style: NSWindow.StyleMask, backing: NSWindow.BackingStoreType, defer flag: Bool) {
        super.init(contentRect: contentRect, styleMask: style, backing: backing, defer: flag)
        isOpaque = true
        backgroundColor = .black
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        becomesKeyOnlyIfNeeded = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func resignKey() {
        super.resignKey()
        // After the event that moved the keys, so a click in the menu's own window doesn't count.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isKeyWindow else { return }
            self.onResignKey?()
        }
    }
}

/// The page round what is being taken, and the line about it.
enum CaptureStyle {
    static let frame = NSColor.white
    /// Outside the white line, so it stands on a white page too.
    static let hairline = NSColor.black.withAlphaComponent(0.3)
    /// Greyscale (Rec. 601 luma) and about half as light: the part in colour is the one bright thing on the page.
    static let dim: CGFloat = 0.52
}

// MARK: - The page's pixels

/// A page screenshot ready for the capture mode: its pixels decoded, and the grey copy the mode shows around the lens.
/// Both are made on a queue of their own. On the main thread, decoding a page-sized PNG and greying it took 45–110 ms
/// each time the mode opened (2124 × 1720 px, 29 Nov 2026), and again at each refresh while the page scrolled under it.
struct CapturePixels: @unchecked Sendable {
    let image: CGImage
    let grey: CGImage?

    /// Makes them from Page.captureScreenshot's reply away from the main thread and hands them back on it; nil when
    /// the reply holds no picture.
    static func prepare(_ shot: String?, then done: @escaping @MainActor (CapturePixels?) -> Void) {
        pending.withLock { $0 += 1 }
        queue.async {
            let pixels = make(shot)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { done(pixels) }
                pending.withLock { $0 -= 1 }
            }
        }
    }

    /// Preparations not yet handed back: the capture harness waits for none before it looks for the overlay.
    static let pending = OSAllocatedUnfairLock(initialState: 0)

    nonisolated static func make(_ shot: String?) -> CapturePixels? {
        guard let decoded = picture(shot)?.image, let image = drawable(decoded) else { return nil }
        return CapturePixels(image: image, grey: dimmed(image))
    }

    /// What is in Page.captureScreenshot's reply.
    nonisolated static func picture(_ shot: String?) -> (png: Data, image: CGImage)? {
        guard let shot, let o = try? JSONSerialization.jsonObject(with: Data(shot.utf8)) as? [String: Any],
              let b64 = o["data"] as? String, let png = Data(base64Encoded: b64),
              let source = CGImageSourceCreateWithData(png as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return (png, image)
    }

    /// A whole page's: its parts one under the other in one picture (WholePageShots).
    nonisolated static func picture(_ page: WholePageShots.Taken?) -> (png: Data, image: CGImage)? {
        guard let page, !page.answers.isEmpty else { return nil }
        if page.answers.count == 1, page.scale == 1 { return picture(page.answers[0]) }
        let parts = page.answers.compactMap { picture($0)?.image }
        func scaled(_ side: Int) -> Int { max(1, Int((CGFloat(side) * page.scale).rounded())) }
        guard parts.count == page.answers.count, let first = parts.first,
              let context = context(scaled(first.width), parts.reduce(0) { $0 + scaled($1.height) }, first.colorSpace) else { return nil }
        context.interpolationQuality = page.scale < 1 ? .high : .none
        var top = context.height
        for part in parts {
            top -= scaled(part.height)
            context.draw(part, in: CGRect(x: 0, y: top, width: context.width, height: scaled(part.height)))
        }
        guard let image = context.makeImage(), let png = png(image) else { return nil }
        return (png, image)
    }

    nonisolated static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    /// A whole page as a PNG, made away from the main thread.
    static func png(ofWholePage page: WholePageShots.Taken?, then done: @escaping @MainActor (Data?) -> Void) {
        queue.async {
            let png = picture(page)?.png
            DispatchQueue.main.async { MainActor.assumeIsolated { done(png) } }
        }
    }

    /// The image in the layout Core Animation draws from (32-bit BGRX). A PNG decodes lazily and as RGBX, so its layer
    /// decoded and converted all 3.6 million pixels on the main thread at its first commit, 14–37 ms. No alpha: a
    /// screenshot has none, and the capture's PNG stays as it was.
    nonisolated private static func drawable(_ image: CGImage) -> CGImage? {
        guard let context = context(image.width, image.height, image.colorSpace) else { return nil }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage()
    }

    nonisolated static func context(_ width: Int, _ height: Int, _ space: CGColorSpace?) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    }

    fileprivate static let queue = DispatchQueue(label: "app.hash.capture-pixels", qos: .userInitiated)
    // No working colour space: the matrix applies to the stored values, as Arc's does. One context for every capture.
    private static let filters = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])

    /// Greyscale by Rec. 601 luma in the image's own (gamma) values, times `CaptureStyle.dim`.
    nonisolated fileprivate static func dimmed(_ image: CGImage) -> CGImage? {
        let k = CaptureStyle.dim
        let filter = CIFilter(name: "CIColorMatrix")!
        filter.setValue(CIImage(cgImage: image), forKey: kCIInputImageKey)
        let row = CIVector(x: 0.299 * k, y: 0.587 * k, z: 0.114 * k, w: 0)
        filter.setValue(row, forKey: "inputRVector")
        filter.setValue(row, forKey: "inputGVector")
        filter.setValue(row, forKey: "inputBVector")
        filter.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        guard let out = filter.outputImage else { return nil }
        return filters.createCGImage(out, from: CGRect(x: 0, y: 0, width: image.width, height: image.height),
                                     format: .BGRA8, colorSpace: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!)
    }
}

/// A full page: its own picture for the clipboard and a file, and a smaller one put together for the screen
/// (CaptureStage.pieces), so a page of twenty screens doesn't fill the memory twice over.
struct CaptureWholePage: @unchecked Sendable {
    /// As Chromium made it, or its parts joined.
    let png: Data
    /// The same, decoded only when it is drawn if it came in one.
    let image: CGImage
    let shown: CGImage
    let grey: CGImage?
    /// The pieces' heights, one under the other in `shown`, where the page is as wide as the screen.
    let heights: [CGFloat]
    /// About a page of three screens at 2x.
    private static let mostPixels: CGFloat = 12_000_000

    static func prepare(_ taken: WholePageShots.Taken?, screen: CGSize, then done: @escaping @MainActor (CaptureWholePage?) -> Void) {
        CapturePixels.pending.withLock { $0 += 1 }
        CapturePixels.queue.async {
            let page = make(taken, screen: screen)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { done(page) }
                CapturePixels.pending.withLock { $0 -= 1 }
            }
        }
    }

    nonisolated static func make(_ taken: WholePageShots.Taken?, screen: CGSize) -> CaptureWholePage? {
        guard let (png, image) = CapturePixels.picture(taken) else { return nil }
        let size = CGSize(width: image.width, height: image.height), pieces = CaptureStage.pieces(of: size, screen: screen)
        let all = pieces.reduce(0) { $0 + $1.height }
        guard all > 0 else { return nil }
        let k = min(1, (mostPixels / (size.width * all)).squareRoot())
        let w = Int((size.width * k).rounded()), h = Int((all * k).rounded())
        guard w > 0, h > 0, let context = CapturePixels.context(w, h, image.colorSpace) else { return nil }
        context.interpolationQuality = k < 1 ? .medium : .none
        var above: CGFloat = 0
        for piece in pieces {
            guard let part = image.cropping(to: piece.integral) else { return nil }
            context.draw(part, in: CGRect(x: 0, y: CGFloat(h) - (above + piece.height) * k, width: CGFloat(w), height: piece.height * k))
            above += piece.height
        }
        // Torn where a part of the page is left out, or the picture would seem to lack it.
        let point = size.width / screen.width * k
        above = 0
        for (piece, next) in zip(pieces, pieces.dropFirst()) {
            above += piece.height
            if next.minY - piece.maxY > 1 { tear(context, y: CGFloat(h) - above * k, point: point) }
        }
        guard let shown = context.makeImage() else { return nil }
        return CaptureWholePage(png: png, image: image, shown: shown, grey: CapturePixels.dimmed(shown), heights: pieces.map { $0.height * k / point })
    }

    /// A white zigzag across the picture, big enough to be seen once the picture hangs small. `point`: a page point's pixels.
    nonisolated private static func tear(_ context: CGContext, y: CGFloat, point: CGFloat) {
        let step = 26 * point
        var points: [CGPoint] = []
        while (points.last?.x ?? 0) < CGFloat(context.width) + step {
            points.append(CGPoint(x: CGFloat(points.count) * step - step, y: y + (points.count % 2 == 0 ? 11 : -11) * point))
        }
        for (width, white, alpha) in [(26, 0, 0.35), (18, 1, 1)] as [(CGFloat, CGFloat, CGFloat)] {
            context.setStrokeColor(CGColor(gray: white, alpha: alpha))
            context.setLineWidth(width * point)
            context.addLines(between: points)
            context.strokePath()
        }
    }
}

// MARK: - Pointers and sound

/// Arc's two capture pointers, drawn the same way: a dark camera with a white outline over an
/// element that a click would take, and a crosshair with that camera at its top right elsewhere.
@MainActor
enum CaptureCursors {
    static let camera: NSCursor = {
        let size = NSSize(width: 24, height: 19)
        let image = NSImage(size: size, flipped: false) { r in
            drawCamera(in: r.insetBy(dx: 1, dy: 1))
            return true
        }
        return NSCursor(image: image, hotSpot: NSPoint(x: size.width / 2, y: size.height / 2))
    }()

    static let cross: NSCursor = {
        let size = NSSize(width: 34, height: 32)
        let image = NSImage(size: size, flipped: false) { _ in
            // The crosshair: 16 pt arms, 1.5 pt dark lines on a light halo, centred 9 pt from the
            // bottom-left; the camera above and right of it.
            let c = NSPoint(x: 9, y: 9)
            for (color, width) in [(NSColor.white.withAlphaComponent(0.8), 3.5), (NSColor(white: 0.17, alpha: 1), 1.5)] {
                color.setStroke()
                let p = NSBezierPath()
                p.lineWidth = width
                p.move(to: NSPoint(x: c.x - 8, y: c.y)); p.line(to: NSPoint(x: c.x + 8, y: c.y))
                p.move(to: NSPoint(x: c.x, y: c.y - 8)); p.line(to: NSPoint(x: c.x, y: c.y + 8))
                p.stroke()
            }
            drawCamera(in: NSRect(x: 12, y: 14, width: 21, height: 16))
            return true
        }
        // Hot spots count from the top-left.
        return NSCursor(image: image, hotSpot: NSPoint(x: 9, y: size.height - 9))
    }()

    /// A camera body with a lens ring and a dot, dark with a white outline, in `r` (y up).
    private static func drawCamera(in r: NSRect) {
        let body = NSRect(x: r.minX, y: r.minY, width: r.width, height: r.height * 0.78)
        let hump = NSRect(x: r.midX - r.width * 0.2, y: body.maxY - 2, width: r.width * 0.4, height: r.height * 0.22 + 2)
        let shape = NSBezierPath(roundedRect: body, xRadius: 3, yRadius: 3)
        shape.append(NSBezierPath(roundedRect: hump, xRadius: 1.5, yRadius: 1.5))
        NSColor.white.setStroke()
        shape.lineWidth = 2
        shape.stroke()
        NSColor(srgbRed: 0.13, green: 0.16, blue: 0.19, alpha: 1).setFill()
        shape.fill()
        let d = body.height * 0.5
        let lens = NSBezierPath(ovalIn: NSRect(x: body.midX - d / 2, y: body.midY - d / 2, width: d, height: d))
        NSColor.white.setStroke()
        lens.lineWidth = 1.4
        lens.stroke()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: NSRect(x: body.maxX - 4.5, y: body.maxY - 4.5, width: 2, height: 2)).fill()
    }
}

/// macOS's own screenshot sound, when a capture is taken (Arc plays its capture.wav there). A
/// system sound plays in the sound server, so the main thread never waits for an output device.
@MainActor
enum CaptureSound {
    private static let id: SystemSoundID? = {
        var id: SystemSoundID = 0
        let url = URL(fileURLWithPath: "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif")
        return AudioServicesCreateSystemSoundID(url as CFURL, &id) == noErr ? id : nil
    }()

    /// Settings ▸ Advanced "Play Hash sound effects" (Arc's "Play Arc sound effects").
    static var enabled = true

    static func play() {
        if enabled, let id { AudioServicesPlaySystemSound(id) }
    }
}
