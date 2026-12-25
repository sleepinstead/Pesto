import AppKit
import Observation
import PestoCore
import PestoEngine

/// Gets Widevine (ProtectedMedia) from Google and puts it where Chromium looks, or takes it away.
@MainActor
@Observable
final class ProtectedMediaModule {
    static let shared = ProtectedMediaModule()

    private(set) var state = ProtectedMedia.State.off

    nonisolated private static var folder: URL { AppPaths.chromiumCache.appendingPathComponent(ProtectedMedia.folder, isDirectory: true) }
    /// The version in the data folder, also read before Chromium starts (PestoStartup).
    nonisolated static var installed: String? {
        ProtectedMedia.newest(in: ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter {
            FileManager.default.fileExists(atPath: folder.appendingPathComponent($0 + "/" + ProtectedMedia.library).path)
        })
    }

    private enum Failure: Error { case answer, checksum, unpack, signature }

    func start(app: AppDelegate) {
        guard Self.installed != nil else { return }
        state = .on
        // Not in a test copy, which goes online only when told to.
        guard ProcessInfo.processInfo.environment["PESTO_DATA_DIR"]?.isEmpty != false else { return }
        let clock = app.composition.clock
        clock.after(30) { [weak self] in
            let last = try? FileManager.default.attributesOfItem(atPath: Self.folder.path)[.modificationDate] as? Date
            guard let self, state == .on, ProtectedMedia.isDue(last: last, now: clock.now) else { return }
            // Ready for the next start; the one in use goes on until then.
            Task { try? await self.fetch { _ in } }
        }
    }

    func turn(on: Bool, over window: NSWindow?) {
        guard !state.isBusy, on != state.isOn else { return }
        guard on else {
            try? FileManager.default.removeItem(at: Self.folder)
            state = state == .on ? .restart(on: false) : .off
            if state != .off { askToRestart("Protected music and video is off", "Google’s module is deleted. Restart to finish.", over: window) }
            return
        }
        let wasLoaded = state == .restart(on: false)
        state = .downloading(0)
        Task {
            do {
                try await fetch { [weak self] in self?.state = .downloading($0) }
                state = wasLoaded ? .on : .restart(on: true)
                if !wasLoaded { askToRestart("Restart Pesto to finish", "Protected music and video can play after that. Some services, like Spotify, can still refuse.", over: window) }
            } catch {
                state = wasLoaded ? .restart(on: false) : .off
                PestoLog.note("protected media: \(error)")
                let wrongFile = error is Failure
                tell("Pesto couldn’t get Google’s module",
                     wrongFile ? "What came isn’t the file Google signed. Nothing was changed." : "Check your connection and try again.", over: window)
            }
        }
    }

    private func fetch(progress: @escaping @MainActor (Int) -> Void) async throws {
        var request = URLRequest(url: ProtectedMedia.feed, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = ProtectedMedia.question(chromium: PestoEngineRuntime.chromiumVersion())
        let (answer, _) = try await AppUpdater.session.data(for: request)
        guard let package = ProtectedMedia.package(in: answer) else { throw Failure.answer }
        if package.version != Self.installed {
            let file = try await AppUpdater.fetchFile(package.url, progress: progress)
            let (work, new) = try await Task.detached(priority: .utility) { try Self.unpack(file, package) }.value
            defer { try? FileManager.default.removeItem(at: work) }
            // Turned off while the weekly look was fetching: the module stays away.
            guard state.isOn else { return }
            try Self.place(new, version: package.version)
            PestoLog.note("protected media: Widevine \(package.version) is in place")
        }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: Self.folder.path)
    }

    private static func place(_ module: URL, version: String) throws {
        let fm = FileManager.default, place = folder.appendingPathComponent(version, isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        if fm.fileExists(atPath: place.path) { try fm.removeItem(at: place) }
        try fm.moveItem(at: module, to: place)
    }

    /// The module, ready to go in, and the folder it is in: only when it is the file Google's list names and its library
    /// has Google's own signature.
    nonisolated private static func unpack(_ file: URL, _ package: ProtectedMedia.Package) throws -> (work: URL, module: URL) {
        let fm = FileManager.default
        defer { try? fm.removeItem(at: file) }
        guard try AppUpdater.sha256(of: file) == package.sha256 else { throw Failure.checksum }
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        guard let start = CrxPackage.archiveStart(header: Array(data.prefix(12))), start < data.count else { throw Failure.unpack }
        let work = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: folder.deletingLastPathComponent(), create: true)
        var whole = false
        defer { if !whole { try? fm.removeItem(at: work) } }
        let zip = work.appendingPathComponent("module.zip"), new = work.appendingPathComponent("module", isDirectory: true)
        try data[start...].write(to: zip)
        guard try ProcessExit.status(of: "/usr/bin/ditto", ["-x", "-k", zip.path, new.path]) == 0 else { throw Failure.unpack }
        guard AppUpdater.isWhole(new.appendingPathComponent(ProtectedMedia.library), team: ProtectedMedia.team) else { throw Failure.signature }
        whole = true
        return (work, new)
    }

    // MARK: What it says

    private func askToRestart(_ title: String, _ message: String, over window: NSWindow?) {
        present(AppDialog(title: title, message: message, actions: [DialogAction("Restart"), DialogAction("Later", role: .cancel)],
                          icon: .app(NSApp.applicationIconImage)), over: window) {
            if $0 == .alertFirstButtonReturn { InstalledBundleWatcher.shared.restart() }
        }
    }

    private func tell(_ title: String, _ message: String, over window: NSWindow?) {
        present(AppDialog(title: title, message: message), over: window) { _ in }
    }

    /// Over Settings, or over the browser when Settings was closed while the module came.
    private func present(_ d: AppDialog, over window: NSWindow?, _ done: @escaping (NSApplication.ModalResponse) -> Void) {
        DispatchQueue.main.async {
            let up = window.flatMap { $0.isVisible ? $0 : nil } ?? AppDialog.parentWindow(fitting: d.width)
            if let up { d.present(over: up, completion: done) } else { done(d.runModal()) }
        }
    }
}
