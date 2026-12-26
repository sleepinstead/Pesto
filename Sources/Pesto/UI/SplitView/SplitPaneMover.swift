import AppKit
import PestoCore

/// Moves a split's panes with the screen: PestoCore's SplitPaneMotion says where each one is, the shell lays them out there.
/// It keeps the views of what is on its way out until they are gone.
@MainActor
final class SplitPaneMover: NSObject {
    private var motion = SplitPaneMotion()
    private var leaving: [UUID: NSView] = [:]
    private var link: CADisplayLink?
    private var last: Double?
    private unowned let area: NSView
    private let onFrame: () -> Void
    /// Under the pane in the hand.
    private let shadow = CardShadowView(look: .lifted)
    /// The size everything was laid out in: a window that changes it ends the motion.
    private var size = CGSize.zero

    init(in area: NSView, onFrame: @escaping () -> Void) {
        (self.area, self.onFrame) = (area, onFrame)
        super.init()
    }

    var isActive: Bool { motion.isActive }
    var held: UUID? { motion.held }
    var ids: Set<UUID> { motion.ids }
    func alpha(_ id: UUID) -> CGFloat { motion.alpha(id) }
    func lead(_ id: UUID) -> CGSize { motion.lead(id) }

    func frame(_ id: UUID) -> CGRect? { motion.frame(id).map { SplitPaneMotion.drawn($0, scale: Double(area.window?.backingScaleFactor ?? 2)) } }

    /// From `now` to `frames`; `leaving` are the views that go, each to its rect.
    func go(from now: [UUID: CGRect], to frames: [UUID: CGRect], entering: [UUID: CGRect] = [:], leaving views: [UUID: (view: NSView, to: CGRect)] = [:], pops: Bool = true) {
        motion.go(from: now, to: frames, entering: entering, leaving: views.mapValues(\.to), pops: pops, still: ReduceMotion.isOn)
        for (id, v) in views {
            leaving[id] = v.view
            v.view.layer?.zPosition = -1
        }
        for id in leaving.keys where frames[id] != nil { leaving.removeValue(forKey: id)?.layer?.zPosition = 0 }
        run()
    }

    /// The view of a pane on its way out, taken over by someone else.
    func takeLeaving(_ id: UUID) -> NSView? { leaving.removeValue(forKey: id) }

    /// The size the panes are laid out in now. Another one than before: they are where the layout has them, at once.
    func laidOut(in new: CGSize) {
        guard new != size else { return }
        size = new
        if motion.isActive { finish() }
    }
    func fits(_ size: CGSize) -> Bool { size == self.size }

    func finish() {
        motion.stop()
        for v in leaving.values { v.removeFromSuperview() }
        leaving = [:]
        link?.invalidate()
        (link, last) = (nil, nil)
        shadow.removeFromSuperview()
    }

    // MARK: In the hand

    func take(_ id: UUID, at point: CGPoint, frame: CGRect, in all: CGRect) {
        motion.take(id, at: point, frame: frame, in: all, time: CACurrentMediaTime())
        run()
    }
    func drag(to point: CGPoint) { motion.drag(to: point, time: CACurrentMediaTime()) }
    func release(to frame: CGRect) {
        motion.release(to: frame, time: CACurrentMediaTime(), still: ReduceMotion.isOn)
        run()
    }

    /// How a pane looks at this moment, after its frame is set: how much of it shows, how big, and how far it is lifted.
    func dress(_ view: NSView, _ id: UUID) {
        let alpha = motion.alpha(id), lift = motion.lift(id), scale = motion.scale(id)
        if view.alphaValue != alpha { view.alphaValue = alpha }
        guard let layer = view.layer else { return }
        let b = view.bounds
        if scale != 1 {
            // About its middle, wherever AppKit keeps the layer's anchor.
            let x = b.width * (0.5 - layer.anchorPoint.x), y = b.height * (0.5 - layer.anchorPoint.y)
            layer.setAffineTransform(CGAffineTransform(translationX: x, y: y).scaledBy(x: scale, y: scale).translatedBy(x: -x, y: -y))
        } else if !CATransform3DIsIdentity(layer.transform) {
            layer.setAffineTransform(.identity)
        }
        guard lift > 0 else {
            if layer.zPosition > 0 {
                layer.zPosition = 0
                shadow.removeFromSuperview()
            }
            return
        }
        layer.zPosition = 20
        if shadow.superview !== area { area.addSubview(shadow, positioned: .below, relativeTo: view) }
        shadow.layer?.zPosition = 19
        shadow.alphaValue = lift
        shadow.cornerRadius = layer.cornerRadius
        let pad = shadow.look.pad
        shadow.frame = view.frame.insetBy(dx: b.width * (1 - scale) / 2 - pad, dy: b.height * (1 - scale) / 2 - pad)
    }

    // MARK: The clock

    private func run() {
        guard motion.isActive else { return }
        guard link == nil else { return }
        // A window that isn't on screen has no frames to move with.
        guard area.window?.isVisible == true else { finish(); return onFrame() }
        let link = area.displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
        watch()
    }

    /// A display link stops when the window leaves the screen; what moved still ends up in its place.
    private func watch(_ seen: Double = -1) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, let link = self.link else { return }
            if link.timestamp != seen { return self.watch(link.timestamp) }
            self.finish()
            self.onFrame()
        }
    }

    @objc private func tick(_ link: CADisplayLink) {
        let dt = last.map { link.targetTimestamp - $0 } ?? link.duration
        last = link.targetTimestamp
        for id in motion.step(dt) { leaving.removeValue(forKey: id)?.removeFromSuperview() }
        for (id, view) in leaving {
            if let f = frame(id), view.frame != f { view.frame = f }
            view.layoutSubtreeIfNeeded()
            dress(view, id)
        }
        if !motion.isActive { finish() }
        onFrame()
    }
}

extension CardShadowView.Look {
    /// The deeper, softer one under a pane in the hand.
    static let lifted = CardShadowView.Look(white: 0, alpha: 0.42, blur: 44, drop: 12, pad: 72)
}

/// The dragged tab's card as it was let go, over the pane it becomes: it dissolves while the pane opens from it.
final class SplitLandingView: NSView {
    init(_ content: NSImage) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = PageSplitDrop.cardFill.cgColor
        layer?.contents = content.layerContents(forContentsScale: 2)
        layer?.contentsScale = 2
        layer?.contentsGravity = .center
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
