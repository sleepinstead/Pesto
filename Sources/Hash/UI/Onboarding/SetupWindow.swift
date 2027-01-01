import AppKit
import HashCore

/// The welcome's window: the stage from edge to edge, with the window's own buttons over it.
final class SetupWindow: InsetLightsWindow {
    private let stage: SetupStageView
    private let model: ImportFlowModel
    private let closed: () -> Void
    private var isDone = false

    init(_ model: ImportFlowModel, closed: @escaping () -> Void) {
        (self.model, self.closed) = (model, closed)
        stage = SetupStageView(model: model)
        super.init(contentRect: NSRect(origin: .zero, size: Self.fitting(NSScreen.main?.visibleFrame.size)), styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = "Welcome to Hash"
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true
        // Light on every Mac: it is one picture.
        appearance = NSAppearance(named: .aqua)
        backgroundColor = .white
        contentView = stage
        insetLights()
    }

    /// The stage's size, or as much of it as the screen has room for.
    static func fitting(_ screen: NSSize?) -> NSSize {
        guard let screen else { return NSSize(width: SetupStage.width, height: SetupStage.height) }
        let scale = min(1, (screen.width - 24) / SetupStage.width, (screen.height - 16) / SetupStage.height)
        return NSSize(width: (SetupStage.width * scale).rounded(), height: (SetupStage.height * scale).rounded())
    }

    /// The red button: on the first launch there is nothing behind it, so Hash quits, and shows this again when it is opened.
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
