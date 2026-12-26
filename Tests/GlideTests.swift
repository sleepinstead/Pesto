import AppKit
import PestoCore

/// Glide (UI/Glide.swift): a view is in its new place at once and what shows of it travels there, on a clock of the test's own.
@main
@MainActor
struct GlideTests {
    static var failed = false
    static func check(_ ok: Bool, _ what: String) {
        print("\(ok ? "ok" : "FAILED"): \(what)")
        if !ok { failed = true }
    }

    final class Flipped: NSView { override var isFlipped: Bool { true } }

    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
    let list = Flipped(frame: NSRect(x: 0, y: 0, width: 400, height: 400))
    let row = Flipped(frame: NSRect(x: 0, y: 0, width: 100, height: 30))
    let inside = NSView(frame: NSRect(x: 80, y: 5, width: 20, height: 20))

    init() {
        window.isReleasedWhenClosed = false
        list.wantsLayer = true
        window.contentView = list
        list.addSubview(row)
        row.addSubview(inside)
        inside.autoresizingMask = [.minXMargin]
        window.orderFrontRegardless()
        window.displayIfNeeded()
        // Time stands still but for `at`.
        list.layer!.speed = 0
        at(0)
    }

    func at(_ t: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        list.layer!.timeOffset = t
        CATransaction.commit()
        CATransaction.flush()
    }
    var shown: CGPoint { row.layer!.presentation()!.position }

    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        ReduceMotion.force(false)
        GlideTests().run()
        exit(failed ? 1 : 0)
    }

    // promise: bug-2315
    func run() {
        let far = NSRect(x: 0, y: 200, width: 100, height: 30), home = row.frame
        Glide.move(row, to: far)
        CATransaction.flush()
        Self.check(row.frame == far, "the view is in its place at once")
        Self.check(abs(shown.y) < 1, "it shows where it was: \(shown.y)")
        at(0.08)
        let mid = shown.y
        Self.check(mid > 20 && mid < 180, "it is on its way: \(mid)")

        // A layout pass on the way.
        row.frame = far
        list.needsLayout = true
        list.layoutSubtreeIfNeeded()
        CATransaction.flush()
        Self.check(abs(shown.y - mid) < 1, "a layout pass doesn't snap it: \(shown.y)")

        // Sent back on the way (bug-2315): from where it shows, at the speed it has.
        at(0.079)
        let speed = (mid - shown.y) / 0.001
        at(0.08)
        Glide.move(row, to: home)
        CATransaction.flush()
        Self.check(abs(shown.y - mid) < 1, "turned round, it goes on from where it shows: \(shown.y), was \(mid)")
        at(0.081)
        let after = (shown.y - mid) / 0.001
        Self.check(speed > 200 && after > speed * 0.6, "and at the speed it had: \(after), was \(speed)")
        var highest = 0.0
        for i in 0..<60 { at(0.08 + Double(i) * 0.02); highest = max(highest, shown.y) }
        Self.check(highest < 200 && abs(shown.y) < 0.5, "it lands without passing the far place: \(highest), \(shown.y)")

        // A change of size keeps what is in it where it belongs.
        Glide.move(row, to: NSRect(x: 0, y: 0, width: 200, height: 30), sized: true)
        CATransaction.flush()
        let width = row.layer!.presentation()!.bounds.width, x = inside.layer!.presentation()!.position.x
        Self.check(abs(width - 100) < 1 && abs(x - 80) < 1 && inside.frame.minX == 180, "it grows from its old size: \(width), \(x)")
        at(5)

        // Let go of by a hand: it goes on as the hand went.
        let now = shown
        Glide.move(row, to: NSRect(x: 200, y: 0, width: 200, height: 30), .spring(.drop(speed: CGVector(dx: 1500, dy: 0))), speed: CGVector(dx: 1500, dy: 0))
        CATransaction.flush()
        at(5.002)
        let thrown = (shown.x - now.x) / 0.002
        Self.check(thrown > 1200 && thrown < 1800, "thrown, it starts at the hand's speed: \(thrown)")
        at(9)

        // Settings' rows: what slides over one that goes covers it, and the edge between them never opens.
        let gone = Flipped(frame: NSRect(x: 0, y: 40, width: 100, height: 60)), next = Flipped(frame: NSRect(x: 0, y: 100, width: 100, height: 30))
        // The sidebar's rows aren't flipped.
        let upright = NSView(frame: NSRect(x: 0, y: 40, width: 100, height: 60))
        for v in [gone, upright, next] { v.wantsLayer = true; list.addSubview(v) }
        CATransaction.flush()
        Glide.move(next, to: NSRect(x: 0, y: 40, width: 100, height: 30))
        for v in [gone, upright] { Glide.curtain(v, above: next) }
        CATransaction.flush()
        // Down to where it shows, in the list.
        func edge(_ v: NSView? = nil) -> CGFloat {
            let v = v ?? gone, m = v.layer!.mask!.presentation()!.frame
            return v.convert(v.convertFromLayer(m), to: list).maxY
        }
        var apart = 0.0, first = edge()
        for i in 0..<10 { at(9 + Double(i) * 0.03)
            for v in [gone, upright] { apart = max(apart, abs(edge(v) - next.layer!.presentation()!.frame.minY)) }
        }
        Self.check(abs(first - 100) < 1 && apart < 0.5, "a row that goes shows down to the one sliding over it: from \(first), at most \(apart) apart")
        first = edge()
        Self.check(first < 45, "until it is covered: \(first)")
        at(12)

        ReduceMotion.force(true)
        var done = false
        Glide.move(row, to: home, sized: true) { done = true }
        CATransaction.flush()
        Self.check(done && shown == .zero, "with Reduce Motion it is there at once")
    }
}
