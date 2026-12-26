import AppKit
import CryptoKit
import Observation
import PestoCore
import Security

/// Pesto's updates from its GitHub releases (AppUpdate): it looks once a day, says so in a row of the sidebar, and on the
/// person's word downloads the release, checks it and puts it in this copy's place as Pesto quits.
@MainActor
@Observable
final class AppUpdater {
    static let shared = AppUpdater()

    private(set) var state = AppUpdateState.idle
    /// Not kept for a test copy: it has the real one's preferences, and would put off its check.
    private(set) var lastChecked = isTestCopy ? nil : UserDefaults.standard.object(forKey: Key.lastChecked) as? Date
    /// Notices put away with their close button, until the next launch (UpdateNotice.key).
    private var dismissed: Set<String> = []

    @ObservationIgnored private weak var app: AppDelegate?
    @ObservationIgnored private var timer: ScheduledWork?
    @ObservationIgnored private var download: Task<Void, Never>?
    /// The checked app that takes this one's place, once it is ready.
    @ObservationIgnored private var staged: URL?
    @ObservationIgnored private var dialog: AppDialog?
    var isAsking: Bool { dialog != nil }

    private enum Key {
        static let lastChecked = "updateLastChecked"
    }

    /// A test copy (PESTO_DATA_DIR) never looks on GitHub: it reads the list of releases named here, on this Mac, or none.
    private static let testFeed: URL? = {
        let env = ProcessInfo.processInfo.environment
        guard env["PESTO_DATA_DIR"]?.isEmpty == false else { return nil }
        return env["PESTO_TEST_UPDATE_FEED"].flatMap(URL.init(string:)).flatMap { $0.host == "127.0.0.1" ? $0 : nil }
    }()
    private static let isTestCopy = ProcessInfo.processInfo.environment["PESTO_DATA_DIR"]?.isEmpty == false
    private static let running = AppVersion(SettingsActions.version)

    // MARK: Looking

    func start(app: AppDelegate) {
        self.app = app
        guard Self.running != nil, !Self.isTestCopy || Self.testFeed != nil else { return }
        // Once the windows are up, and then each hour whether a day has gone by: a Mac asleep overnight still checks.
        let clock = app.composition.clock
        clock.after(15) { [weak self] in self?.checkIfDue(clock.now) }
        timer = clock.every(60 * 60) { [weak self] in self?.checkIfDue(clock.now) }
    }

    private func checkIfDue(_ now: Date) {
        guard app?.store.settings.checksForUpdates == true, state.looksAgain, dialog == nil,
              AppUpdate.isDue(last: lastChecked, now: now) else { return }
        check(asked: false)
    }

    /// Settings' button and Pesto ▸ Check for Updates…: what it finds, or that there is nothing, comes in a dialog.
    func press() {
        switch state {
        case .idle: check(asked: true)
        case .available(let release): show(release)
        case .ready: restart()
        case .checking, .downloading: break
        }
    }

    private func check(asked: Bool) {
        guard let running = Self.running else {
            return tell("Pesto can’t check for updates", "This copy has no version number.")
        }
        let betas = app?.store.settings.betaUpdates == true
        let feed = Self.testFeed ?? AppUpdate.feed
        // An update already waiting keeps its row while Pesto looks for a newer one.
        if state == .idle { state = .checking }
        let before = state
        Task {
            do {
                var request = URLRequest(url: feed, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                let (data, response) = try await Self.session.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.server }
                let found = try AppUpdate.newest(in: data, after: running, betas: betas, host: Self.testFeed?.host ?? "github.com")
                lastChecked = Date()
                // A waiting update is looked up again at the next launch, so its row comes back.
                if !Self.isTestCopy { UserDefaults.standard.set(found == nil ? lastChecked : nil, forKey: Key.lastChecked) }
                PestoLog.note("updates: \(found.map { "\($0.version) is out" } ?? "none") after \(running)")
                // Its dialog opened, or its download began, in the meantime.
                guard before == .checking || (state == before && dialog == nil) else { return }
                guard let found else {
                    state = .idle
                    if asked { tell("Pesto is up to date", "\(running) is the newest version.") }
                    return
                }
                state = .available(found)
                if asked { show(found) }
            } catch {
                if before == .checking { state = .idle }
                PestoLog.note("updates: the check failed: \(error.localizedDescription)")
                if asked { tell("Pesto couldn’t check for updates", "Check your connection and try again.") }
            }
        }
    }

    /// Without cookies, cache or saved sign-ins.
    /// The list and the download: no version of Pesto or macOS goes along.
    static let session = URLSession(configuration: NetworkRequests.withoutTraces(timeout: 60, headers: ["User-Agent": "Pesto"]))

    // MARK: What the sidebar and the dialogs say

    var notice: UpdateNotice? {
        UpdateNotice.current(replacedBy: InstalledBundleWatcher.shared.replacedBy, update: state, dismissed: dismissed)
    }

    func dismissNotice() { if let notice { dismissed.insert(notice.key) } }

    /// The sidebar's row or its toast's button clicked.
    func pressNotice() {
        guard let notice else { return }
        if notice.kind == .replaced { restart() } else { press() }
    }

    /// The dialog stays up while the update comes and then offers the restart. Put away before that, the download goes on and
    /// the sidebar says when it is ready.
    private func show(_ release: AppRelease) {
        let d = AppDialog(title: "Pesto \(release.version) is available",
                          actions: [DialogAction("Update"), DialogAction("Later", role: .cancel)],
                          picture: .pesto, link: .init(title: "Release notes") { [weak self] in
                              self?.dialog?.close()
                              self?.app?.openReleases(release.page.absoluteString)
                          })
        d.staysOpen = { [weak self] index in
            guard let self, index == 0, state == .available(release) else { return false }
            fetch(release)
            return true
        }
        present(d) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn, state == .ready(release) else { return }
            restart()
        }
    }

    private func tell(_ title: String, _ message: String, openPage: Bool = false) {
        let actions = openPage ? [DialogAction("Open Download Page"), .cancel] : [DialogAction("OK")]
        // It takes the place of the update's own dialog.
        dialog?.close()
        dialog = nil
        present(AppDialog(title: title, message: message, actions: actions, picture: .pesto)) { [weak self] response in
            if openPage, response == .alertFirstButtonReturn { self?.app?.openReleases() }
        }
    }

    private func present(_ d: AppDialog, _ done: @escaping (NSApplication.ModalResponse) -> Void) {
        // One at a time: a second press while it is up changes nothing.
        guard dialog == nil else { return }
        dialog = d
        // Once the click that got here is over: the dialog's buttons take no click before that.
        DispatchQueue.main.async { [weak self] in
            let finish: (NSApplication.ModalResponse) -> Void = { response in
                if self?.dialog === d { self?.dialog = nil }
                done(response)
            }
            if let window = AppDialog.parentWindow(fitting: d.width) { d.present(over: window, completion: finish) } else { finish(d.runModal()) }
        }
    }

    // MARK: Installing

    private enum Failure: Error { case server, checksum, unpack, notPesto, signature }

    private func fetch(_ release: AppRelease) {
        let bundle = Bundle.main.bundleURL
        // A copy opened from the disk image, or in a folder this person can't change, has no place to put the new one.
        guard !bundle.path.contains("/AppTranslocation/"), FileManager.default.isWritableFile(atPath: bundle.deletingLastPathComponent().path) else {
            return tell("Pesto can’t update itself here", "Move Pesto to your Applications folder and open it from there.", openPage: true)
        }
        state = .downloading(release, 0)
        dialog?.progress = .init(title: "Downloading", percent: 0)
        download = Task {
            do {
                let zip = try await Self.fetchFile(release.download) { [weak self] percent in
                    guard let self, case .downloading(release, let shown) = state, percent > shown else { return }
                    state = .downloading(release, percent)
                    dialog?.progress = .init(title: "Downloading", percent: percent)
                }
                let id = Bundle.main.bundleIdentifier ?? ""
                staged = try await Task.detached(priority: .utility) { try Self.unpack(zip, release: release, replacing: bundle, identifier: id) }.value
                state = .ready(release)
                dialog?.progress = nil
                dialog?.actions = DialogActions([DialogAction("Restart Pesto"), DialogAction("Later", role: .cancel)])
                PestoLog.note("updates: \(release.version) is ready")
            } catch {
                PestoLog.note("updates: \(release.version) failed: \(error)")
                switch error {
                case Failure.checksum, Failure.unpack, Failure.notPesto, Failure.signature:
                    state = .failed(release, wrongFile: true)
                    tell("Pesto didn’t install \(release.version)", "The download was damaged. Nothing was changed.", openPage: true)
                default:
                    state = .failed(release, wrongFile: false)
                    tell("The download stopped", "Check your connection and try again.")
                }
            }
        }
    }

    /// The file at `url`, and its percent as it comes, in steps of 5: each one draws the sidebar's banner again.
    static func fetchFile(_ url: URL, progress: @escaping @MainActor (Int) -> Void) async throws -> URL {
        let kept = FileManager.default.temporaryDirectory.appendingPathComponent("Pesto-update-\(UUID().uuidString).zip")
        var watch: NSKeyValueObservation?
        defer { watch?.invalidate() }
        return try await withCheckedThrowingContinuation { answer in
            let task = session.downloadTask(with: url) { file, response, error in
                answer.resume(with: Result {
                    if let error { throw error }
                    guard let file, (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.server }
                    try FileManager.default.moveItem(at: file, to: kept)
                    return kept
                })
            }
            watch = task.progress.observe(\.fractionCompleted) { p, _ in
                let percent = Int(p.fractionCompleted * 20) * 5
                DispatchQueue.main.async { progress(percent) }
            }
            task.resume()
        }
    }

    /// The app in the zip, once the zip is the one GitHub lists and the app is this one, whole, and from the same signer.
    /// It is unpacked on the volume it goes to, so taking the old one's place is a rename.
    nonisolated private static func unpack(_ zip: URL, release: AppRelease, replacing bundle: URL, identifier: String) throws -> URL {
        defer { try? FileManager.default.removeItem(at: zip) }
        guard try sha256(of: zip) == release.sha256 else { throw Failure.checksum }
        let folder = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: bundle, create: true)
        do {
            guard try ProcessExit.status(of: "/usr/bin/ditto", ["-x", "-k", zip.path, folder.path]) == 0 else { throw Failure.unpack }
            let new = folder.appendingPathComponent("Pesto.app")
            guard let info = NSDictionary(contentsOf: new.appendingPathComponent("Contents/Info.plist")),
                  info["CFBundleIdentifier"] as? String == identifier,
                  (info["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init) == release.version else { throw Failure.notPesto }
            guard isWhole(new, team: teamID(of: bundle)) else { throw Failure.signature }
            return new
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    nonisolated static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        while let part = try handle.read(upToCount: 1 << 20), !part.isEmpty { hash.update(data: part) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Every file matches the app's signature. A copy signed by an Apple Developer team takes only that team's.
    nonisolated static func isWhole(_ app: URL, team: String?) -> Bool {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return false }
        if let team {
            let text = "anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""
            guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess else { return false }
        }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }

    /// The team that signed `bundle`; nil for a build without a Developer ID.
    nonisolated private static func teamID(of bundle: URL) -> String? {
        var code: SecStaticCode?
        var info: CFDictionary?
        guard SecStaticCodeCreateWithPath(bundle as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    }

    /// Restarts into the new copy, asking first when a download would be cancelled.
    private func restart() { InstalledBundleWatcher.shared.restart() }

    /// The shell lines and app paths that put a ready update in place once this process is gone; nil without one. Quitting
    /// runs them, and a restart runs them before it opens Pesto again.
    func takeSwap() -> (script: String, app: String, new: String)? {
        guard case .ready = state, let staged else { return nil }
        self.staged = nil
        return (AppUpdate.swap, Bundle.main.bundlePath, staged.path)
    }

    /// Pesto quits without a restart: the update still goes in.
    func installOnQuit() {
        guard let swap = takeSwap() else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while kill -0 \"$3\" 2>/dev/null; do sleep 0.1; done\n" + swap.script,
                       "pesto-update", swap.app, swap.new, String(ProcessInfo.processInfo.processIdentifier)]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
    }
}
