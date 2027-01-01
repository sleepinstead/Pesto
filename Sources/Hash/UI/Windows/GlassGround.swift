import AppKit
import SwiftUI

/// The ground of every dialog, toast, the find bar, Settings and the import: what is behind it, blurred, under a tint that
/// keeps words readable on a white page and a black one alike (`DialogPalette.glass`, the pop-up lists' too). Solid with
/// Reduce transparency.
final class GlassGround: NSView {
    private let blur = NSVisualEffectView()
    private let tint: Tint
    /// A toast's own changes as it unfolds.
    var corner: CGFloat {
        didSet {
            guard corner != oldValue else { return }
            blur.maskImage = Self.mask(corner)
            tint.layer?.cornerRadius = corner
        }
    }
    private static var masks: [CGFloat: NSImage] = [:]
    /// To the half point: one image each, however often a toast passes it.
    private static func mask(_ corner: CGFloat) -> NSImage? {
        guard corner > 0 else { return nil }
        let corner = (corner * 2).rounded() / 2
        if let mask = masks[corner] { return mask }
        let mask = NSImage.roundedMask(radius: corner)
        masks[corner] = mask
        return mask
    }

    /// `corner` 0 leaves the shape to the window.
    /// `thin` shows more of what is behind (`DialogPalette.menuGlass`), as a menu does.
    init(corner: CGFloat, edge: Bool = true, thin: Bool = false) {
        self.corner = corner
        tint = Tint(corner: corner, edge: edge, thin: thin)
        super.init(frame: .zero)
        blur.material = .menu
        blur.state = .active
        blur.maskImage = Self.mask(corner)
        for view in [blur, tint] {
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: ReduceTransparency.changed, object: nil)
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func refresh() {
        blur.isHidden = ReduceTransparency.shared.isOn
        tint.needsDisplay = true
    }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Drawn in a browser window, or over Capture's picture of the page, the page is in the same window; a panel's is in the
        // window behind.
        blur.blendingMode = window?.styleMask.contains(.resizable) == true || window?.isOpaque == true ? .withinWindow : .behindWindow
    }

    private final class Tint: NSView {
        private let edge: Bool, thin: Bool

        init(corner: CGFloat, edge: Bool, thin: Bool) {
            self.edge = edge
            self.thin = thin
            super.init(frame: .zero)
            wantsLayer = true
            layer?.cornerRadius = corner
            layer?.cornerCurve = .continuous
        }
        required init?(coder: NSCoder) { fatalError() }

        override var wantsUpdateLayer: Bool { true }
        override func updateLayer() {
            let palette = DialogPalette.of(effectiveAppearance)
            layer?.backgroundColor = (ReduceTransparency.shared.isOn ? NSColor(palette.card) : NSColor(thin ? palette.menuGlass : palette.glass)).cgColor
            layer?.borderColor = NSColor(palette.ink, alpha: palette.edgeOpacity).cgColor
            layer?.borderWidth = edge ? 1 : 0
        }
    }
}

/// The ground under a SwiftUI dialog, whose edge the dialog draws.
struct GlassSurface: NSViewRepresentable {
    let corner: CGFloat
    let dark: Bool

    func makeNSView(context: Context) -> GlassGround { GlassGround(corner: corner, edge: false) }
    func updateNSView(_ view: GlassGround, context: Context) { view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua) }
}
