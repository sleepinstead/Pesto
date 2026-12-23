import AppKit
import PestoCore

/// A New Tab's row in the sidebar: the mark's arch in one flat grey, as Dia's.
enum HomeRowMark {
    static let image: NSImage = {
        let icon = NSImage(size: NSSize(width: 32, height: 32), flipped: true) { r in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            let h = r.width * 0.66, w = h * HomeMark.width / HomeMark.height
            c.addPath(HomeMark.arch(in: CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h)))
            c.setFillColor(CGColor(gray: 0.56, alpha: 1))
            c.fillPath()
            return true
        }
        icon.accessibilityDescription = "New Tab"
        return icon
    }()
}
