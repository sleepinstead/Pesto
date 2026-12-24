import AppKit

/// Keeps an old copy of Pesto from standing in for a new one. Chromium lets one process
/// own the profile and hands every later launch to it, so a new download opened while
/// an old Pesto is still running (closed windows, launch at login) used to show the old
/// version. It runs from main.swift before Chromium starts.
enum NewestCopy {
    static let version = shortVersion(at: Bundle.main.bundleURL) ?? ""

    /// Numeric, so 0.1.10 is newer than 0.1.9 and 0.0.0-dev is older than any release.
    static func isOlder(_ a: String, than b: String) -> Bool {
        a.compare(b, options: .numeric) == .orderedAscending
    }

    /// Read from disk rather than through Bundle, which caches Info.plist per path.
    static func shortVersion(at bundle: URL) -> String? {
        NSDictionary(contentsOf: bundle.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
    }

    /// A running Pesto older than this one that owns our profile is asked to quit, so this
    /// launch takes over instead of being handed to it. Its SingletonLock names it
    /// ("host-pid"), which also leaves PESTO_DATA_DIR copies on other profiles alone.
    @MainActor static func replaceOlderRunningCopy() {
        guard let other = profileOwner(), let url = other.bundleURL,
              let theirs = shortVersion(at: url), isOlder(theirs, than: version) else { return }
        let pid = other.processIdentifier
        NSLog("Pesto: \(version) replaces the running \(theirs) (pid \(pid))")
        other.terminate()
        while !waitForExit(pid, seconds: 10) {
            switch stillOpenAlert(theirs, pid: pid) {
            case .OK: break
            case .alertFirstButtonReturn: other.terminate()
            case .alertSecondButtonReturn: other.forceTerminate()
            default: other.activate(); exit(0)
            }
        }
        // As in relaunch(): give Chromium a moment to let go of the profile.
        usleep(300_000)
    }

    /// Shown when the old copy has not quit, usually because its "Warn before quitting"
    /// prompt is up. That prompt is centred and its app is in front, so this one floats
    /// above the centre and stays visible while Pesto is not active (the launch may not
    /// have activated it yet), and it closes by itself (.OK) once the old copy is gone.
    @MainActor private static func stillOpenAlert(_ theirs: String, pid: pid_t) -> NSApplication.ModalResponse {
        let alert = AppDialog(title: "Pesto \(theirs) is still open",
                              message: "Quit it to open Pesto \(version). If it asked whether to quit, choose Quit.",
                              actions: [DialogAction("Try Again"), DialogAction("Force Quit", role: .destructive), .cancel], icon: .tile("macwindow.on.rectangle", .main))
        let window = alert.prepareWindow()
        window.hidesOnDeactivate = false
        if let screen = NSScreen.main?.visibleFrame {
            let size = window.frame.size
            window.setFrameOrigin(NSPoint(x: screen.midX - size.width / 2, y: screen.midY + 170))
        }
        // runModal resets the level, so raise it once the modal session runs.
        RunLoop.current.perform(inModes: [.modalPanel]) {
            MainActor.assumeIsolated {
                window.level = .floating
                window.orderFrontRegardless()
            }
        }
        let gone = Timer(timeInterval: 0.2, repeats: true) { _ in
            if kill(pid, 0) != 0 && errno == ESRCH { MainActor.assumeIsolated { NSApp.stopModal(withCode: .OK) } }
        }
        RunLoop.current.add(gone, forMode: .modalPanel)
        defer { gone.invalidate() }
        return alert.runModal(over: nil)
    }

    private static func profileOwner() -> NSRunningApplication? {
        let lock = AppPaths.chromiumCache.appendingPathComponent("SingletonLock").path
        guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: lock),
              let pid = target.split(separator: "-").last.flatMap({ pid_t($0) }), pid != getpid(),
              let app = NSRunningApplication(processIdentifier: pid),
              app.bundleIdentifier == Bundle.main.bundleIdentifier else { return nil }
        return app
    }

    private static func waitForExit(_ pid: pid_t, seconds: Double) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while kill(pid, 0) == 0 || errno != ESRCH {
            if Date() > deadline { return false }
            usleep(100_000)
        }
        return true
    }
}
