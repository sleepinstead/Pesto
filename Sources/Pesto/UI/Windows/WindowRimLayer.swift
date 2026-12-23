import AppKit
import QuartzCore

/// The light line just inside a browser window's edge while the system's shadow, which draws it, is off (WindowRim, bug-1881):
/// a border on a layer over everything in the window, with the window's corners. A layer, not a view: it takes no clicks,
/// and AppKit lays out no view of its own over the theme frame's.
@MainActor
final class WindowRimLayer {
    private weak var window: NSWindow?
    private let layer = CALayer()
    /// The line on the window, nil while it is off.
    private(set) var rim: WindowRim?

    init(window: NSWindow) {
        self.window = window
        layer.name = "pesto.windowRim"
        layer.cornerCurve = .continuous
        layer.zPosition = 10_000
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        layer.isHidden = true
    }

    /// On with the look for the window's appearance and whether it is key, or off.
    func show(_ on: Bool, active: Bool) {
        guard let window, let host = window.contentView, let hostLayer = host.layer else { return }
        let rim = on ? WindowRim.look(dark: window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua,
                                      active: active) : nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if layer.superlayer !== hostLayer { hostLayer.addSublayer(layer) }
        layer.frame = hostLayer.bounds
        if let rim {
            layer.borderWidth = rim.width
            layer.borderColor = CGColor(gray: 1, alpha: rim.white)
            layer.cornerRadius = DrawnWindowShadow.cornerRadius(of: window)
        }
        layer.isHidden = rim == nil
        CATransaction.commit()
        self.rim = rim
    }

}
