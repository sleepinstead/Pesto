import AppKit

@main
enum SidebarCreationMenuTests {
    private static var checks = 0

    @MainActor
    static func main() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let mark = CAShapeLayer()
        mark.bounds = CGRect(origin: .zero, size: SidebarPlusMark.size)
        mark.path = SidebarPlusMark.path
        mark.lineWidth = SidebarPlusMark.lineWidth
        mark.lineCap = .round
        let inked = SidebarPlusMark.path.copy(strokingWithWidth: SidebarPlusMark.lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 10).boundingBox
        expect(inked.size == CGSize(width: 14, height: 14), "Arc's visible plus occupies 14 by 14 points")
        expect(abs(inked.midX - 7) < 0.001 && abs(inked.midY - 7) < 0.001, "the plus turns about its own centre")
        SidebarPlusMark.turn(mark, open: true, animated: true)
        let turn = mark.animation(forKey: "turn") as? CASpringAnimation
        // The layer's y runs up: a clockwise turn is a negative angle (bug-944: Pesto turned it the other way).
        expect(abs(mark.transform.m12 - sin(-.pi / 4)) < 0.0001 && abs(mark.transform.m11 - cos(.pi / 4)) < 0.0001,
               "an open menu leaves the plus turned 45° clockwise into an ×, as Arc turns it")
        expect(turn.map { abs($0.stiffness - pow(2 * .pi / 0.2, 2)) < 0.01 && abs($0.damping - 4 * .pi * 0.5 / 0.2) < 0.01
                          && ($0.toValue as? CGFloat) == -.pi / 4 } == true, "the plus springs open, clockwise")
        SidebarPlusMark.turn(mark, open: false, animated: false)
        expect(mark.transform.m12 == 0 && mark.animation(forKey: "turn") == nil, "closing without animation puts the plus straight back")
        // The space header's chevron (bug-944) turns about its own centre: AppKit's frameCenterRotation moved the view's
        // frame through the turn, so the chevron swung about another point on its way.
        let chevron = ChevronTurnView(frame: NSRect(x: 0, y: 0, width: 20, height: 20))
        chevron.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
        chevron.layout()
        guard let turn = chevron.layer?.sublayers?.first else { return expect(false, "the chevron draws in a layer of its own") }
        expect(turn.anchorPoint == CGPoint(x: 0.5, y: 0.5) && turn.position == CGPoint(x: 10, y: 10), "the chevron's layer turns about the box's centre")
        chevron.turn(to: .pi / 2, duration: 0.12)
        let spin = turn.animation(forKey: "turn") as? CABasicAnimation
        expect(spin?.keyPath == "transform.rotation.z" && (spin?.toValue as? CGFloat) == .pi / 2 && spin?.duration == 0.12,
               "collapsing turns it a quarter in 0.12 s")
        expect(abs(turn.frame.midX - 10) < 0.001 && abs(turn.frame.midY - 10) < 0.001 && chevron.frame.origin == .zero,
               "turned, its centre and the view's frame stay where they were")
        chevron.turn(to: 0, duration: nil)
        expect(turn.animation(forKey: "turn") == nil && chevron.angle == 0, "without a window it points down again at once")
        print("Sidebar + button: \(checks) checks passed")
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        if !condition() { fatalError(message) }
    }
}
