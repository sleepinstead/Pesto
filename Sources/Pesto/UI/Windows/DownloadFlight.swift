import AppKit
import QuartzCore

/// Arc's download animation (DownloadsUI.DownloadToLibrary: a window over the browser
/// window, a "projectile" icon with g, vx0, vy0, apex and apexTime, and a "bin" at the
/// Library button). Measured on Arc 1.170 at 60 fps, 27 Oct 2026:
/// - the glyph launches from the pointer as the download starts, rises 90 pt to its apex,
///   then falls under g ≈ 2630 pt/s² at a constant horizontal speed onto the Library
///   button (about 1.1 s for a launch from the top of a 1084 pt window);
/// - it is a disc with a down arrow, 32 pt at launch, 48 pt at the
///   apex, shrinking linearly to 10 pt on arrival; it fades in over the climb, and the
///   arrow turns from ↘ to ↓ during the first half of the flight;
/// Its colours are Pesto's: the main button's ink, white on Dark and black on Light, over a soft shadow.
@MainActor
enum DownloadFlight {
    nonisolated static let gravity: CGFloat = 2630
    nonisolated static let apexHeight: CGFloat = 90
    private static let maxDiameter: CGFloat = 48
    private static var flights: [NSPanel] = []

    /// Flies the glyph from `from` to `to` (screen points) over `window`, and calls `landed` as it arrives.
    static func launch(over window: NSWindow, from: NSPoint, to: NSPoint, landed: @escaping () -> Void) {
        let frame = window.frame
        // From the window's edge when the pointer has left it: the glyph shows only inside.
        let from = NSPoint(x: min(max(from.x, frame.minX), frame.maxX), y: min(max(from.y, frame.minY), frame.maxY))
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        let view = FlippedView(frame: NSRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        panel.contentView = view
        window.addChildWindow(panel, ordered: .above)

        // Top-left coordinates inside the panel, like Arc's window-sized view.
        func local(_ p: NSPoint) -> CGPoint { CGPoint(x: p.x - frame.minX, y: frame.maxY - p.y) }
        let path = Trajectory(start: local(from), end: local(to))

        let icon = CALayer()
        icon.bounds = CGRect(x: 0, y: 0, width: maxDiameter, height: maxDiameter)
        icon.contents = glyph(dark: window.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        icon.contentsScale = window.backingScaleFactor
        icon.shadowColor = NSColor.black.cgColor
        icon.shadowOpacity = 0.3
        icon.shadowRadius = 8
        icon.shadowOffset = CGSize(width: 0, height: 2)
        icon.opacity = 0
        view.layer?.addSublayer(icon)

        let samples = 66
        var positions: [NSValue] = [], transforms: [NSValue] = [], opacities: [NSNumber] = [], times: [NSNumber] = []
        for i in 0...samples {
            let p = CGFloat(i) / CGFloat(samples)
            positions.append(NSValue(point: path.point(at: p * path.duration)))
            let apexP = path.apexTime / path.duration
            // Diameter: 32 → 48 at the apex → 10 on arrival.
            let d = p < apexP ? 32 + 16 * p / apexP : 48 - 38 * (p - apexP) / (1 - apexP)
            let turn = min(1, p / 0.5)
            let angle = -(1 - turn * turn * (3 - 2 * turn)) * (.pi / 4)  // ↘ (45°) eased to ↓
            var t = CATransform3DMakeScale(d / maxDiameter, d / maxDiameter, 1)
            t = CATransform3DRotate(t, angle, 0, 0, 1)
            transforms.append(NSValue(caTransform3D: t))
            opacities.append(NSNumber(value: Double(min(1, p / apexP))))
            times.append(NSNumber(value: Double(p)))
        }
        func track(_ key: String, _ values: [Any]) -> CAKeyframeAnimation {
            let a = CAKeyframeAnimation(keyPath: key)
            a.values = values
            a.keyTimes = times
            a.calculationMode = .linear
            return a
        }
        let group = CAAnimationGroup()
        group.animations = [track("position", positions), track("transform", transforms), track("opacity", opacities)]
        group.duration = path.duration
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false

        flights.append(panel)
        CATransaction.begin()
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated {
                window.removeChildWindow(panel)
                panel.orderOut(nil)
                flights.removeAll { $0 === panel }
                landed()
            }
        }
        icon.add(group, forKey: "flight")
        CATransaction.commit()
    }

    /// The button takes the glyph in: a small bounce about its middle.
    static func bounce(_ button: NSView) {
        guard let layer = button.layer else { return }
        let grow = CAKeyframeAnimation(keyPath: "sublayerTransform")
        grow.values = [1, 1.35, 0.92, 1].map { (s: CGFloat) in
            // A view's layer scales about its corner.
            let at = CGPoint(x: layer.bounds.width * (0.5 - layer.anchorPoint.x), y: layer.bounds.height * (0.5 - layer.anchorPoint.y))
            var t = CATransform3DMakeTranslation(at.x * (1 - s), at.y * (1 - s), 0)
            t = CATransform3DScale(t, s, s, 1)
            return NSValue(caTransform3D: t)
        }
        grow.keyTimes = [0, 0.35, 0.7, 1]
        grow.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 3)
        grow.duration = 0.34
        layer.add(grow, forKey: "download")
    }

    /// Projectile from `start` to `end` in top-left coordinates: the apex 90 pt above the
    /// higher of the two, gravity pulling down, horizontal speed constant.
    struct Trajectory {
        let start: CGPoint, end: CGPoint
        let apexTime: CGFloat, duration: CGFloat, vx: CGFloat, vy: CGFloat

        init(start: CGPoint, end: CGPoint) {
            self.start = start
            self.end = end
            let apexY = min(start.y, end.y) - DownloadFlight.apexHeight
            let g = DownloadFlight.gravity
            apexTime = sqrt(2 * (start.y - apexY) / g)
            duration = apexTime + sqrt(2 * (end.y - apexY) / g)
            vy = -g * apexTime
            vx = (end.x - start.x) / duration
        }

        func point(at t: CGFloat) -> CGPoint {
            CGPoint(x: start.x + vx * t, y: start.y + vy * t + DownloadFlight.gravity * t * t / 2)
        }
    }

    /// The glyph at its largest: a disc in the main button's colour with a down arrow.
    private static func glyph(dark: Bool) -> NSImage {
        let d = maxDiameter, colors = DialogPalette(dark: dark)
        return NSImage(size: NSSize(width: d, height: d), flipped: false) { rect in
            NSColor(colors.main).setFill()
            NSBezierPath(ovalIn: rect).fill()
            let config = NSImage.SymbolConfiguration(pointSize: d * 0.42, weight: .semibold).applying(.init(paletteColors: [NSColor(colors.mainInk)]))
            if let arrow = NSImage(systemSymbolName: "arrow.down", accessibilityDescription: nil)?.withSymbolConfiguration(config) {
                let s = arrow.size
                arrow.draw(in: NSRect(x: (d - s.width) / 2, y: (d - s.height) / 2, width: s.width, height: s.height))
            }
            return true
        }
    }
}
