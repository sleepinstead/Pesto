import AppKit

/// The clip over the sidebar's space pages, on a real view in an offscreen window (SpaceClipView, bug-679).
@main
enum PagerMaskTests {
    private static var checks = 0

    @MainActor
    static func main() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        followsTheColumnAtOnce()
        theNextSpaceStaysInTheSidebar()
        try thePagerIsClipped()
        print("PagerMaskTests: \(checks) checks passed")
    }

    private static func expect(_ condition: Bool, _ message: String) {
        checks += 1
        guard condition else {
            FileHandle.standardError.write("FAIL: \(message)\n".data(using: .utf8)!)
            exit(1)
        }
    }

    /// A pager on screen as far as Core Animation knows, which eases a property only on such a layer.
    @MainActor
    private static func pager(width: CGFloat) -> (NSWindow, SpaceClipView) {
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 600, height: 700), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 700))
        root.wantsLayer = true
        window.contentView = root
        let v = SpaceClipView(frame: NSRect(x: 0, y: 0, width: width, height: 700))
        v.overhang = 8
        root.addSubview(v)
        window.orderFrontRegardless()
        CATransaction.flush()
        return (window, v)
    }

    // promise: bug-679
    /// The next space's column showed at the screen's edge while the clip eased in after a narrowing column. Its size
    /// follows the column at once.
    @MainActor
    private static func followsTheColumnAtOnce() {
        let (window, v) = pager(width: 417)
        for width: CGFloat in [270, 417] {
            v.setFrameSize(NSSize(width: width, height: 700))
            let mask = v.layer?.mask
            expect(mask?.frame == CGRect(x: 0, y: -8, width: width, height: 708), "the clip is the column's size (\(mask?.frame ?? .zero))")
            expect((mask?.animationKeys() ?? []).isEmpty, "the clip moves with the column, not after it (\(mask?.animationKeys() ?? []))")
        }
        window.orderOut(nil)
    }

    /// 22 Dec 2026: with two spaces, the second one's favorites hint, name and New Tab row were drawn over the web page.
    @MainActor
    private static func theNextSpaceStaysInTheSidebar() {
        let (window, v) = pager(width: 270)
        let next = NSView(frame: NSRect(x: 270, y: 0, width: 270, height: 700))
        next.wantsLayer = true
        next.layer?.backgroundColor = NSColor.red.cgColor
        v.addSubview(next)
        let here = NSView(frame: NSRect(x: 0, y: 0, width: 270, height: 700))
        here.wantsLayer = true
        here.layer?.backgroundColor = NSColor.green.cgColor
        v.addSubview(here)
        window.contentView!.layoutSubtreeIfNeeded()
        // The window server's own picture isn't there for an offscreen window, so this asks the clip what it lets through.
        guard let mask = v.layer?.mask, let fill = mask.backgroundColor else { return expect(false, "the sidebar's spaces are clipped") }
        func shows(_ view: NSView) -> Bool { mask.frame.insetBy(dx: 1, dy: 1).intersects(view.frame) }
        expect(fill.alpha == 1 && shows(here), "the open space's column shows")
        expect(!shows(next), "the next space's column doesn't show past the sidebar")
        window.orderOut(nil)
    }

    /// The pager itself is such a view: without this the two checks above pass while the app's sidebar isn't clipped.
    private static func thePagerIsClipped() throws {
        let source = try String(contentsOfFile: "Sources/Pesto/UI/Sidebar/List/SpacePagerView.swift", encoding: .utf8)
        expect(source.contains("class SpacePagerView: SpaceClipView"), "the sidebar's pager clips its spaces")
        expect(!source.contains("layer?.mask ="), "nothing in the pager takes the clip off")
    }
}
