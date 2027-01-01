import AppKit

/// The view the sidebar's space pages slide in. The spaces' columns lie side by side on one strip, so this clip is the
/// only thing that keeps the neighbours from showing over the page beside the sidebar. It is the pager's own: it was once
/// part of the downloads list's fade, and went with it. Its size follows the column at once, never eased, or the next
/// space shows past a narrowing column's edge (bug-679).
class SpaceClipView: NSView {
    /// Room above the top favorites for a playing tab's notes.
    var overhang: CGFloat = 0 { didSet { clip() } }
    private let clipMask = CALayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        clip()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        clip()
    }

    override func layout() {
        super.layout()
        clip()
    }

    private func clip() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clipMask.backgroundColor = .black
        clipMask.frame = CGRect(x: 0, y: -overhang, width: bounds.width, height: bounds.height + overhang)
        if let layer, layer.mask !== clipMask { layer.mask = clipMask }
        CATransaction.commit()
    }
}
