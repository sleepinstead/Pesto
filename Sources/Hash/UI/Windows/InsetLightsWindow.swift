import AppKit

/// A window whose content goes up to its top edge, with the traffic lights in line with what stands there, 26 pt down. Lower
/// than macOS puts them, and an empty toolbar, which would lower them too, takes the clicks meant for the buttons beside them.
class InsetLightsWindow: NSWindow {
    private static let lights = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton]

    func insetLights() {
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        titlebarSeparatorStyle = .none
        for type in Self.lights {
            guard let button = standardWindowButton(type) else { continue }
            button.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(placeLights), name: NSView.frameDidChangeNotification, object: button)
        }
        placeLights()
    }

    /// Again whenever macOS puts them back.
    @objc private func placeLights() {
        var moved = false
        for (i, type) in Self.lights.enumerated() {
            guard let button = standardWindowButton(type), let bar = button.superview else { continue }
            let to = NSPoint(x: 19 + CGFloat(i) * 20, y: bar.bounds.height - 26 - button.frame.height / 2)
            if abs(button.frame.minX - to.x) > 0.5 || abs(button.frame.minY - to.y) > 0.5 {
                button.setFrameOrigin(to)
                moved = true
            }
        }
        if moved { refitLightsHover() }
    }

    /// They reach past the foot of the title bar, where the press went to what is under them.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, let light = light(at: event.locationInWindow) { return light.mouseDown(with: event) }
        super.sendEvent(event)
    }
    func light(at point: NSPoint) -> NSButton? {
        Self.lights.compactMap { standardWindowButton($0) }.first { $0.isEnabled && !$0.isHidden && $0.convert($0.bounds, to: nil).contains(point) }
    }
}

extension NSWindow {
    /// The frame's hover area for the lights is laid out where AppKit put them: rebuilt from where they are now.
    func refitLightsHover() {
        guard let frame = contentView?.superview else { return }
        let sel = NSSelectorFromString("_updateMouseTracking")
        guard frame.responds(to: sel) else { HashLog.note("lights hover: frame has no _updateMouseTracking"); return }
        frame.perform(sel)
    }
}
