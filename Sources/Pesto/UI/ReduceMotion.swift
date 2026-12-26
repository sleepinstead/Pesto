import AppKit

/// System Settings ▸ Accessibility ▸ Display ▸ Reduce motion, read where an animation decides whether to move.
/// A test can stand in for the switch (`forced`).
enum ReduceMotion {
    /// Written on the main thread only.
    /// What the test set, nil for macOS's. SwiftUI's accessibilityReduceMotion doesn't see it, so a view that
    /// reads that one takes this first.
    nonisolated(unsafe) private(set) static var forced: Bool? = testOff ? false : nil

    /// PESTO_TEST_REDUCE=off: a test copy takes Reduce motion and Reduce transparency as off, whatever the Mac says.
    /// GitHub's virtual Mac has both on, and the tests read what a Mac with them off shows.
    static let testOff = ProcessInfo.processInfo.environment["PESTO_TEST_REDUCE"] == "off"

    static var isOn: Bool { forced ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// How long something takes to get to its place: none of it with the switch on. Fades keep their time.
    static func time(_ duration: TimeInterval) -> TimeInterval { isOn ? 0 : duration }

    @MainActor static func force(_ on: Bool?) { forced = on }
}
