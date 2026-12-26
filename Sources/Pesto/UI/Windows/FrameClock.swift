import AppKit
import QuartzCore

/// Ticks a view with the screen while something it draws moves, and once more at the end. That last tick comes in a window
/// that is not on screen too, where a display link never fires.
@MainActor
final class FrameClock: NSObject {
    private var link: CADisplayLink?
    private var end = 0.0
    private let tick: () -> Void

    init(_ tick: @escaping () -> Void) { self.tick = tick }
    static var now: Double { CACurrentMediaTime() }

    /// Goes on for `time` from now, or for as long as it would have anyway.
    func run(_ time: Double, in view: NSView) {
        end = max(end, Self.now + time)
        if link == nil, view.window?.isVisible == true {
            let link = view.displayLink(target: self, selector: #selector(step))
            link.add(to: .main, forMode: .common)
            self.link = link
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + time + 0.02) { [weak self] in self?.stopIfDone() }
    }

    func stop() {
        link?.invalidate()
        link = nil
        end = 0
    }

    @objc private func step() { tick() }

    private func stopIfDone() {
        guard end > 0, Self.now >= end else { return }
        stop()
        tick()
    }
}
