import AppKit
import HashCore
import QuartzCore

/// The page as Capture shows it: grey round a white frame, the picture that jumps out of it, Full Page's screens and the
/// surface below, all where the stage (HashCore's CaptureStage) has them at this moment.
@MainActor
class CaptureScene: NSView {
    private(set) var stage: CaptureStage
    private var pixels: CapturePixels
    let surface = CaptureSurface()
    /// Once everything has come to rest: the window of one that left goes then.
    var onRest: (() -> Void)?

    private let colour = CALayer(), greyFull = CALayer(), greyHoled = CALayer(), hole = CAShapeLayer()
    /// The long page going by under Full Page's screens.
    private let plane = CALayer()
    private let ring = CAShapeLayer(), hairlines = CAShapeLayer()
    private var tiles: [Tile] = []
    private let picture = Picture()
    private let chip = Chip()
    private lazy var clock = FrameClock { [weak self] in self?.pose() }

    /// A picture in its white edge, with the flash over it.
    private final class Picture: CALayer {
        let image = CALayer(), flash = CALayer()
        override init() {
            super.init()
            backgroundColor = NSColor.white.cgColor
            shadowColor = NSColor.black.cgColor
            shadowRadius = 22
            shadowOffset = CGSize(width: 0, height: 18)
            image.contentsGravity = .resize
            image.minificationFilter = .trilinear
            image.masksToBounds = true
            flash.backgroundColor = NSColor.white.cgColor
            for layer in [image, flash] { addSublayer(layer) }
            isHidden = true
        }
        override init(layer: Any) { super.init(layer: layer) }
        required init?(coder: NSCoder) { fatalError() }
    }

    /// One of Full Page's screens on its way off the page.
    private final class Tile: CALayer {
        let flash = CALayer()
        override init() {
            super.init()
            contentsGravity = .resize
            minificationFilter = .trilinear
            flash.backgroundColor = NSColor.white.cgColor
            addSublayer(flash)
            isHidden = true
        }
        override init(layer: Any) { super.init(layer: layer) }
        required init?(coder: NSCoder) { fatalError() }
    }

    /// The area's size, beside its corner.
    private final class Chip: NSView {
        var text = "" { didSet { if text != oldValue { needsDisplay = true } } }
        static let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func draw(_ dirtyRect: NSRect) {
            let palette = DialogPalette.of(effectiveAppearance)
            Draw.box(bounds, corner: 8, NSColor(palette.card))
            Draw.text(text, Self.font, NSColor(palette.title), in: bounds, alignment: .center)
        }
    }

    init(frame: NSRect, pixels: CapturePixels) {
        stage = CaptureStage(page: frame.size)
        stage.still = ReduceMotion.isOn
        self.pixels = pixels
        super.init(frame: frame)
        wantsLayer = true
        guard let root = layer else { return }
        root.masksToBounds = false
        unmoved {
            for l in [colour, greyFull, greyHoled] {
                l.frame = bounds
                l.contentsGravity = .resize
                root.addSublayer(l)
            }
            plane.contentsGravity = .resize
            hole.fillRule = .evenOdd
            hole.frame = bounds
            greyHoled.mask = hole
            let clip = CALayer()
            clip.frame = bounds
            clip.masksToBounds = true
            clip.addSublayer(plane)
            root.addSublayer(clip)
            for l in [hairlines, ring] {
                l.fillRule = .evenOdd
                root.addSublayer(l)
            }
            ring.fillColor = CaptureStyle.frame.cgColor
            hairlines.fillColor = CaptureStyle.hairline.cgColor
            root.addSublayer(picture)
        }
        show(pixels)
        addSubview(chip)
        addSubview(surface)
        pose()
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func unmoved(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }

    /// The page and the picture as they are now, to stay in the place of this one while it is on its way to another window.
    func standIn() -> CaptureScene {
        let copy = CaptureScene(frame: bounds, pixels: pixels)
        copy.stage = stage
        copy.unmoved {
            copy.picture.image.contents = picture.image.contents
            copy.draw()
        }
        return copy
    }

    // MARK: Pictures

    func show(_ pixels: CapturePixels) {
        self.pixels = pixels
        unmoved {
            colour.contents = pixels.image
            greyFull.contents = pixels.grey
            greyHoled.contents = pixels.grey
        }
    }

    /// What was taken, or that with what was drawn on it.
    func setPicture(_ image: CGImage) { unmoved { picture.image.contents = image } }

    /// The long page and the screens it is cut in.
    func setPage(_ page: CaptureWholePage) {
        unmoved {
            plane.contents = page.grey
            tiles.forEach { $0.removeFromSuperlayer() }
            var y: CGFloat = 0
            tiles = page.heights.map { height in
                let tile = Tile(), all = page.heights.reduce(0, +), h = CGFloat(page.shown.height)
                tile.contents = page.shown.cropping(to: CGRect(x: 0, y: y / all * h, width: CGFloat(page.shown.width), height: height / all * h))
                y += height
                layer?.insertSublayer(tile, below: picture)
                return tile
            }
            picture.image.contents = page.shown
        }
    }

    // MARK: Motion

    /// Sends parts of it elsewhere, from where they show.
    func move(_ change: (inout CaptureStage, Double) -> Void) {
        let now = FrameClock.now
        change(&stage, now)
        clock.run(stage.ends(after: now) - now, in: self)
        pose()
    }

    /// The surface turns into `face`, or goes.
    func turn(to face: CaptureStage.Face?, rows: [[CaptureBar.Button]] = [], after delay: Double = 0) {
        guard face != surface.face || rows.isEmpty == false else { return }
        let held = surface.hold(face, in: bounds.width, rows: rows)
        move { $0.show(face, size: held.size, items: held.items, at: $0.still ? 0 : delay, now: $1) }
    }

    private func pose() {
        stage.advance(to: FrameClock.now)
        unmoved(draw)
        guard !stage.isMoving else { return }
        clock.stop()
        onRest?()
    }

    private func shown(_ part: CaptureStage.Part) -> CGFloat { min(1, max(0, stage[part])) }

    private func draw() {
        let veil = shown(.veil), lit = shown(.frame)
        greyFull.opacity = Float(veil * (1 - lit))
        greyHoled.opacity = Float(veil)
        let clear = CGRect(x: stage[.left], y: stage[.top], width: max(1, stage[.right] - stage[.left]), height: max(1, stage[.bottom] - stage[.top]))
        func path(_ out: CGFloat) -> CGPath {
            let r = clear.insetBy(dx: -out, dy: -out), corner = min(max(0, CaptureStage.corner - CaptureStage.line + out), r.width / 2, r.height / 2)
            return CGPath(roundedRect: r, cornerWidth: corner, cornerHeight: corner, transform: nil)
        }
        func between(_ paths: CGPath...) -> CGPath {
            let all = CGMutablePath()
            paths.forEach { all.addPath($0) }
            return all
        }
        let line = CaptureStage.line, whole = CGPath(rect: bounds, transform: nil)
        hole.path = lit > 0.01 ? between(whole, path(0)) : whole
        ring.path = between(path(line), path(0))
        hairlines.path = between(path(line + 1), path(line))
        ring.opacity = Float(lit)
        hairlines.opacity = Float(lit)

        // The page going by.
        plane.opacity = Float(shown(.plane))
        plane.isHidden = plane.opacity < 0.01
        if !plane.isHidden { plane.frame = CGRect(x: 0, y: -stage[.scroll], width: bounds.width, height: stage.pieces.reduce(0, +)) }
        for (i, tile) in tiles.enumerated() where i < stage.pieces.count {
            tile.opacity = Float(shown(.tile(i)))
            tile.isHidden = tile.opacity < 0.01
            guard !tile.isHidden else { continue }
            let s = max(0.001, stage[.tileScale(i)])
            tile.setAffineTransform(.identity)
            tile.bounds = CGRect(x: 0, y: 0, width: bounds.width * s, height: stage.pieces[i] * s)
            tile.position = CGPoint(x: stage[.tileX(i)], y: stage[.tileY(i)])
            tile.setAffineTransform(CGAffineTransform(rotationAngle: stage[.tileTurn(i)] * .pi / 180))
            tile.flash.frame = tile.bounds
            tile.flash.opacity = Float(shown(.tileFlash(i)))
        }

        picture.opacity = Float(shown(.photo))
        picture.isHidden = picture.opacity < 0.01
        if !picture.isHidden {
            let s = max(0.001, stage[.scale]), flat = stage[.squash], edge = max(0, stage[.edge])
            let size = CGSize(width: stage.picture.width * s * (1 + flat), height: stage.picture.height * s * (1 - flat))
            picture.setAffineTransform(.identity)
            picture.bounds = CGRect(x: 0, y: 0, width: size.width + 2 * edge, height: size.height + 2 * edge)
            picture.position = CGPoint(x: stage[.x], y: stage[.y])
            picture.setAffineTransform(CGAffineTransform(rotationAngle: stage[.turn] * .pi / 180))
            let corner = min(7, size.width / 4, size.height / 4) * min(1, edge / 8)
            picture.cornerRadius = corner + edge * 0.75
            picture.shadowOpacity = Float(0.34 * min(1, edge / 8))
            picture.shadowPath = CGPath(roundedRect: picture.bounds, cornerWidth: min(picture.cornerRadius, picture.bounds.width / 2),
                                        cornerHeight: min(picture.cornerRadius, picture.bounds.height / 2), transform: nil)
            for l in [picture.image, picture.flash] {
                l.frame = CGRect(x: edge, y: edge, width: size.width, height: size.height)
                l.cornerRadius = corner
            }
            picture.flash.opacity = Float(shown(.flash))
        }

        let beside = shown(.chip)
        chip.alphaValue = beside
        chip.isHidden = beside < 0.01
        if !chip.isHidden {
            chip.text = CaptureStage.size(stage.framed.size)
            let w = Draw.width(chip.text, Chip.font) + 18
            chip.frame = NSRect(x: min(max(clear.maxX - w, 6), bounds.width - w - 6), y: min(clear.maxY + 10, bounds.height - 30), width: w, height: 24)
        }
        surface.pose(stage)
    }
}
