import AppKit

/// Keeps a menu closed when the click that closed it lands on its own button (PestoCore MenuPress).
@MainActor
final class MenuPresses {
    static let shared = MenuPresses()

    private var state = MenuPress()
    private var monitor: Any?
    private var closings: [ObjectIdentifier: NSObjectProtocol] = [:]

    private init() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] e in
            MainActor.assumeIsolated { self?.state.pressed(at: e.timestamp) }
            return e
        }
    }

    /// Asked before `menu` opens: true when the click under way is the one that closed it.
    func staysClosed(_ menu: String) -> Bool {
        let type = NSApp.currentEvent?.type
        return state.staysClosed(menu, byClick: type == .leftMouseDown || type == .leftMouseUp)
    }

    func closed(_ menu: String) { state.closed(menu, at: ProcessInfo.processInfo.systemUptime) }

    /// Notes when `popover` starts to close, which is on the mouse-down outside it.
    func watch(_ popover: NSPopover, as menu: String) {
        let id = ObjectIdentifier(popover)
        closings[id] = NotificationCenter.default.addObserver(forName: NSPopover.willCloseNotification, object: popover, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.closed(menu)
                self.closings.removeValue(forKey: id).map(NotificationCenter.default.removeObserver)
            }
        }
    }

    static func name(_ view: NSView) -> String { "view:\(ObjectIdentifier(view).hashValue)" }
}

extension NSMenu {
    /// Opens under a button, and leaves it closed when this click is the one that closed it.
    @MainActor
    func toggle(from button: NSView, at point: NSPoint, in view: NSView? = nil, positioning item: NSMenuItem? = nil) {
        let presses = MenuPresses.shared, name = MenuPresses.name(button)
        guard !presses.staysClosed(name) else { return }
        popUp(positioning: item, at: point, in: view ?? button)
        presses.closed(name)
    }
}
