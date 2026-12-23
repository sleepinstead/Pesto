import AppKit

/// The badge on the Library button's download bin while downloads run (bug-272), after Arc's
/// DownloadProgressBadge (BaseHomeComponents). Its fields: progress, a ring with its own opacity,
/// an icon by name and size, a completion mark that scales and fades in, and an overall scale and
/// opacity. Its size and colours are Arc 1.175's (PestoCore's DownloadBin, bug-1172): a pale disc under a
/// ring in Arc's blue, standing in for the file while the download runs. Its timings are Pesto's.
@MainActor
final class DownloadProgressBadgeView: NSView {
    nonisolated static let size: CGFloat = DownloadBin.badgeSize
    /// This badge's diameter: the bin's, or the larger one a running row shows on Library ▸ Downloads.
    let side: CGFloat
    private let disc = CAShapeLayer()
    private let track = CAShapeLayer()
    private let ring = CAShapeLayer()
    private let arrow = CALayer()
    private let check = CALayer()
    private var shown: Double?
    private var hideWork: DispatchWorkItem?

    init(side: CGFloat = DownloadProgressBadgeView.size) {
        self.side = side
        super.init(frame: NSRect(x: 0, y: 0, width: side, height: side))
        wantsLayer = true
        guard let layer else { return }
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        disc.path = CGPath(ellipseIn: bounds, transform: nil)
        // The ring starts at 12 o'clock and runs clockwise (the layer is flipped: y down).
        let ringPath = CGMutablePath()
        ringPath.addArc(center: CGPoint(x: bounds.midX, y: bounds.midY), radius: side / 2 - DownloadBin.ringWidth / 2,
                        startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: false)
        for l in [track, ring] {
            l.path = ringPath
            l.fillColor = nil
            l.lineWidth = DownloadBin.ringWidth
            l.lineCap = .round
        }
        ring.strokeEnd = 0
        for l in [arrow, check] {
            l.frame = bounds.insetBy(dx: side / 4, dy: side / 4)
            l.contentsGravity = .resizeAspect
        }
        check.opacity = 0
        for l in [disc, track, ring, arrow, check] { layer.addSublayer(l) }
        layer.opacity = 0
        setAccessibilityElement(true)
        setAccessibilityRole(.progressIndicator)
        setAccessibilityLabel("Downloads")
        paint()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func paint() {
        // Arc's blue on its pale disc, on a light sidebar and on the Library's dark page alike.
        func color(_ c: RGB) -> NSColor { NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1) }
        let ink = color(DownloadBin.ink)
        let scale = window?.backingScaleFactor ?? 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.fillColor = color(DownloadBin.disc).cgColor
        disc.shadowColor = NSColor.black.cgColor
        disc.shadowOpacity = 0.18
        disc.shadowRadius = 1.5
        disc.shadowOffset = CGSize(width: 0, height: 0.5)
        track.strokeColor = ink.withAlphaComponent(DownloadBin.trackOpacity).cgColor
        ring.strokeColor = ink.cgColor
        arrow.contents = Self.symbol("arrow.down", size: side * 0.45, ink: ink, scale: scale)
        check.contents = Self.symbol("checkmark", size: side * 0.45, ink: ink, scale: scale)
        for l in [arrow, check] { l.contentsScale = scale }
        CATransaction.commit()
    }

    private static func symbol(_ name: String, size: CGFloat, ink: NSColor, scale: CGFloat) -> CGImage? {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: .bold).applying(.init(paletteColors: [ink]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else { return nil }
        var rect = NSRect(origin: .zero, size: image.size)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: [.ctm: AffineTransform(scale: scale)])
    }

    /// `progress` of the downloads still running, nil once none is; `finished` when the last one
    /// ended with a file. Arc's badge goes either way, with no check (DownloadBin.marksFinish, bug-1747).
    /// A row's badge (bug-1172): drawn at `progress` at once, without the bin's entrance, as the list redraws its rows.
    func set(progress: Double) {
        guard let layer else { return }
        hideWork?.cancel()
        hideWork = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for l in [ring, track, arrow] { l.opacity = 1 }
        check.opacity = 0
        ring.strokeEnd = min(max(progress, 0), 1)
        layer.opacity = 1
        CATransaction.commit()
        shown = progress
    }
}
