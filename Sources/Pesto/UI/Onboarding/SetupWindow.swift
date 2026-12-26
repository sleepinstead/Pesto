import AppKit
import PestoCore

/// The welcome's window: the stage from edge to edge, with the window's own buttons over it.
final class SetupWindow: NSWindow {
    private let stage: SetupStageView
    private let model: ImportFlowModel
    private let closed: () -> Void
    private var isDone = false

    init(_ model: ImportFlowModel, closed: @escaping () -> Void) {
        (self.model, self.closed) = (model, closed)
        stage = SetupStageView(model: model)
        super.init(contentRect: NSRect(origin: .zero, size: Self.fitting(NSScreen.main?.visibleFrame.size)), styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = "Welcome to Pesto"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true
        // Light on every Mac: it is one picture.
        appearance = NSAppearance(named: .aqua)
        backgroundColor = .white
        contentView = stage
        for type in Self.lights {
            standardWindowButton(type)?.postsFrameChangedNotifications = true
            if let button = standardWindowButton(type) {
                NotificationCenter.default.addObserver(self, selector: #selector(placeLights), name: NSView.frameDidChangeNotification, object: button)
            }
        }
        placeLights()
    }

    /// The stage's size, or as much of it as the screen has room for.
    static func fitting(_ screen: NSSize?) -> NSSize {
        guard let screen else { return NSSize(width: SetupStage.width, height: SetupStage.height) }
        let scale = min(1, (screen.width - 24) / SetupStage.width, (screen.height - 16) / SetupStage.height)
        return NSSize(width: (SetupStage.width * scale).rounded(), height: (SetupStage.height * scale).rounded())
    }

    private static let lights = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton]
    @objc private func placeLights() {
        for (i, type) in Self.lights.enumerated() {
            guard let button = standardWindowButton(type), let bar = button.superview else { continue }
            let to = NSPoint(x: 19 + CGFloat(i) * 20, y: bar.bounds.height - 26 - button.frame.height / 2)
            if abs(button.frame.minX - to.x) > 0.5 || abs(button.frame.minY - to.y) > 0.5 { button.setFrameOrigin(to) }
        }
    }

    /// The red button: on the first launch there is nothing behind it, so Pesto quits, and shows this again when it is opened.
    override func performClose(_ sender: Any?) {
        guard !model.isRunning else { return NSSound.beep() }
        if model.mode == .firstLaunch { NSApp.terminate(sender) } else { close() }
    }

    override func close() {
        guard !isDone else { return }
        isDone = true
        NotificationCenter.default.removeObserver(self)
        super.close()
        // The stage's display link holds it until it is out of a window.
        contentView = nil
        closed()
    }

    /// Goes from over the browser window that took its place.
    func fade() {
        ignoresMouseEvents = true
        orderFront(nil)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.3
            animator().alphaValue = 0
        }, completionHandler: { MainActor.assumeIsolated { self.close() } })
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, attachedSheet == nil, stage.key(event) { return }
        super.sendEvent(event)
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, attachedSheet == nil, event.modifierFlags.contains(.command) else { return super.performKeyEquivalent(with: event) }
        // Its own ⌘W: File's closes the tab in the browser window behind. The first launch is gone through, or quit.
        if event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command, event.charactersIgnoringModifiers == "w" {
            if model.mode != .firstLaunch { performClose(nil) }
            return true
        }
        return stage.key(event) || super.performKeyEquivalent(with: event)
    }
}
