import AppKit
import PestoCore

/// Slides a view to a new frame. The view is there at once, so clicks, drops and layout already find it in its place, and what
/// shows travels the way on a spring in the window server, which goes on while the main thread is busy closing a tab.
/// Every slide is added to the ones still running: a view sent elsewhere on its way goes on from where it shows, at the speed
/// it has. With Reduce Motion it is only there at once.
@MainActor
enum Glide {
    enum Way {
        case spring(GlideMotion)
        case curve(TimeInterval, CAMediaTimingFunction)

        /// About how long it takes: a window can only travel on a curve.
        var time: TimeInterval { switch self { case .spring(let motion): motion.response; case .curve(let time, _): time } }
        var timing: CAMediaTimingFunction { switch self { case .spring: CAMediaTimingFunction(name: .easeOut); case .curve(_, let timing): timing } }
    }

    /// `sized`: a change of its size shows on the way too, and what is in it keeps its place in it.
    /// `speed`: what a hand let go of it with, in points a second of the view it is in.
    static func move(_ view: NSView, to frame: NSRect, _ way: Way = .spring(.row), sized: Bool = false, speed: CGVector = .zero,
                     done: (() -> Void)? = nil) {
        guard view.frame != frame || done != nil else { return }
        guard !ReduceMotion.isOn, way.time > 0, view.window != nil, !view.isHidden, view.frame != .zero, let layer = view.layer else {
            view.frame = frame
            done?()
            return
        }
        let parts = sized && view.frame.size != frame.size ? view.subviews.compactMap(\.layer) : []
        let was = layer.position, size = layer.bounds.size, partsWere = parts.map(\.position)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let done { CATransaction.setCompletionBlock { MainActor.assumeIsolated(done) } }
        view.frame = frame
        slide(layer, from: was, way, speed: speed)
        if !parts.isEmpty {
            view.layoutSubtreeIfNeeded()
            let now = layer.bounds.size
            for (key, by) in [("bounds.size.width", size.width - now.width), ("bounds.size.height", size.height - now.height)] where by != 0 {
                add(layer, key, by, way)
            }
            for (part, at) in zip(parts, partsWere) { slide(part, from: at, way) }
        }
        CATransaction.commit()
    }

    /// Fades it in where it stands.
    static func fadeIn(_ view: NSView, _ duration: TimeInterval, _ timing: CAMediaTimingFunction = CAMediaTimingFunction(name: .easeOut)) {
        // One that was still fading out comes back from what shows of it.
        fade(view, from: view.layer?.animation(forKey: "fadeIn") == nil ? 0 : view.layer?.presentation()?.opacity ?? 0, to: 1, duration, timing)
    }

    /// Fades it out where it stands; `done` comes too when it was sent back in on the way.
    static func fadeOut(_ view: NSView, _ duration: TimeInterval, _ timing: CAMediaTimingFunction = CAMediaTimingFunction(name: .easeOut),
                        done: @escaping () -> Void) {
        fade(view, from: view.layer?.presentation()?.opacity ?? 1, to: 0, duration, timing, done: done)
    }

    private static func fade(_ view: NSView, from: Float, to: Float, _ duration: TimeInterval, _ timing: CAMediaTimingFunction, done: (() -> Void)? = nil) {
        guard let layer = view.layer, view.window != nil else {
            view.alphaValue = CGFloat(to)
            done?()
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let done { CATransaction.setCompletionBlock { MainActor.assumeIsolated(done) } }
        view.alphaValue = CGFloat(to)
        let fade = CABasicAnimation(keyPath: "opacity")
        (fade.fromValue, fade.toValue) = (from, to)
        (fade.duration, fade.timingFunction) = (duration, timing)
        layer.add(fade, forKey: "fadeIn")
        CATransaction.commit()
    }

    /// `view` went `dy` points without a slide of its own (what it is in scrolled): it goes that way from where it was.
    static func follow(_ view: NSView, dy: CGFloat, _ way: Way) {
        guard dy != 0, !ReduceMotion.isOn, view.window != nil, let layer = view.layer else { return }
        add(layer, "position.y", dy, way)
    }

    /// `layer` stands in its place already and came from `was`.
    private static func slide(_ layer: CALayer, from was: CGPoint, _ way: Way, speed: CGVector = .zero) {
        let dx = was.x - layer.position.x, dy = was.y - layer.position.y
        if dx != 0 { add(layer, "position.x", dx, way, push: GlideMotion.push(speed.dx, way: -dx)) }
        if dy != 0 { add(layer, "position.y", dy, way, push: GlideMotion.push(speed.dy, way: -dy)) }
    }

    private static func add(_ layer: CALayer, _ key: String, _ by: CGFloat, _ way: Way, push: Double = 0) {
        let a: CABasicAnimation
        switch way {
        case .spring(let motion):
            let spring = CASpringAnimation(perceptualDuration: motion.response, bounce: motion.bounce)
            spring.initialVelocity = push
            spring.duration = spring.settlingDuration
            a = spring
        case .curve(let time, let timing):
            a = CABasicAnimation()
            (a.duration, a.timingFunction) = (time, timing)
        }
        (a.keyPath, a.isAdditive, a.fromValue, a.toValue) = (key, true, by, 0)
        // Each its own key: one of the same name would take its place instead of adding to it.
        count += 1
        layer.add(a, forKey: "glide \(count)")
    }
    private static var count = 0

    /// `view` shows only down to the top of `edge`, which stands beside it and is on its way: what slides over it closes over
    /// it, or lets it out, like a drawer.
    static func curtain(_ view: NSView, above edge: NSView) {
        guard let layer = view.layer, let moving = edge.layer, let list = view.superview else { return }
        let ways = (moving.animationKeys() ?? []).filter { $0.hasPrefix("glide ") }
            .compactMap { moving.animation(forKey: $0) as? CABasicAnimation }.filter { $0.keyPath == "position.y" }
        guard !ways.isEmpty else { return layer.mask = nil }
        // Wider than the view: its shadow reaches past it.
        let tall: CGFloat = 4000, wide: CGFloat = 40, mask = CALayer()
        mask.backgroundColor = .black
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { if layer.mask === mask, view.alphaValue > 0 { layer.mask = nil } } }
        mask.frame = view.convertToLayer(view.convert(NSRect(x: view.frame.minX - wide, y: edge.frame.minY - tall, width: view.frame.width + 2 * wide, height: tall), from: list))
        layer.mask = mask
        // The same slides, so the two never part. In a view that isn't flipped they go the other way.
        for way in ways {
            guard let copy = way.copy() as? CABasicAnimation, let by = copy.fromValue as? CGFloat else { continue }
            copy.fromValue = view.isFlipped == list.isFlipped ? by : -by
            mask.add(copy, forKey: nil)
        }
        CATransaction.commit()
    }
}
