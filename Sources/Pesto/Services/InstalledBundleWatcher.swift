import AppKit
import Observation

/// Notices when Pesto.app on disk was replaced by another build while this copy runs (PestoCore InstalledBundle), and
/// offers a restart into it: Chromium starts each new page's process from the bundle on disk, so pages stop opening
/// once it holds another engine. It reads one Info.plist and never goes online.
@MainActor
@Observable
final class InstalledBundleWatcher {
    static let shared = InstalledBundleWatcher()

    /// The version of the Pesto.app on disk once it is another build than this running copy.
    private(set) var replacedBy: String?

    @ObservationIgnored private weak var app: AppDelegate?
    @ObservationIgnored private var running: InstalledBundle.Version?
    @ObservationIgnored private var check: ScheduledWork?
    @ObservationIgnored private var clock: Scheduler?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    /// Restarts into the copy on disk, asking first when a download would be cancelled.
    func restart() {
        guard let app else { return }
        guard DownloadHistory.shared.hasRunningDownloads else { return app.relaunch() }
        // Asked once the click that got here is over: the question's buttons take no click before that.
        DispatchQueue.main.async { [weak app] in
            guard let app, app.confirmQuitCancellingDownloads() else { return }
            app.relaunch()
        }
    }

    func start(app: AppDelegate) {
        self.app = app
        clock = app.composition.clock
        let info = Bundle.main.infoDictionary
        running = (info?["CFBundleShortVersionString"] as? String).flatMap { short in
            (info?["CFBundleVersion"] as? String).map { InstalledBundle.Version(short: short, build: $0) }
        }
        guard running != nil else { return }
        updateTimer(active: NSApp?.isActive ?? false)
        let nc = NotificationCenter.default
        observers = [
            nc.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.updateTimer(active: true)
                    self?.checkInstalledBundle()
                }
            },
            nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateTimer(active: false) }
            },
        ]
    }

    private func updateTimer(active: Bool) {
        check?.cancel()
        check = active ? clock?.every(30) { [weak self] in self?.checkInstalledBundle() } : nil
    }

    /// Every 30 s while active, when Pesto comes forward, and at once when a page's process ended (PerfEngine): one that
    /// can't start is how a replaced bundle shows itself first.
    func checkInstalledBundle() {
        guard let running else { return }
        let plist = Bundle.main.bundleURL.appendingPathComponent("Contents/Info.plist")
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let onDisk = (try? Data(contentsOf: plist)).flatMap(InstalledBundle.Version.init(infoPlist:))
            let version = InstalledBundle.replacement(running: running, onDisk: onDisk)
            DispatchQueue.main.async {
                guard let self, version != self.replacedBy else { return }
                self.replacedBy = version
                if let version {
                    PestoLog.note("Pesto.app on disk is \(version) (\(onDisk?.build ?? "")), not this copy; restart offered")
                }
            }
        }
    }
}
