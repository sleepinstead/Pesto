import AppKit
import Observation

/// System Settings ▸ Accessibility ▸ Display ▸ Reduce transparency, in one place: the sidebar's backdrop (ShellView),
/// the floating sidebar and the now-playing player all follow it while Pesto runs (the player only took it at the next
/// theme or space change). `changed` is posted after `isOn` is up to date, so its observers never read the old value,
/// which observing macOS's own notification beside this one couldn't promise.
@Observable
final class ReduceTransparency: @unchecked Sendable {
    static let shared = ReduceTransparency()
    static let changed = Notification.Name("PestoReduceTransparencyChanged")
    /// Written on the main thread only.
    private(set) var isOn = ReduceTransparency.testOff ? false : NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    @ObservationIgnored private var forced: Bool? = ReduceTransparency.testOff ? false : nil
    /// PESTO_TEST_REDUCE=off: off from the start in a test copy, as ReduceMotion (GitHub's virtual Mac has it on).
    private static var testOff: Bool { ProcessInfo.processInfo.environment["PESTO_TEST_REDUCE"] == "off" }
    @ObservationIgnored private var observer: NSObjectProtocol?

    @MainActor func start() {
        guard observer == nil else { return }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        update()
    }

    @MainActor func force(_ on: Bool?) {
        forced = on
        update()
    }

    @MainActor private func update() {
        let on = forced ?? NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        guard on != isOn else { return }
        isOn = on
        NotificationCenter.default.post(name: Self.changed, object: nil)
    }
}
