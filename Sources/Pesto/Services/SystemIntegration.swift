import AppKit
import Observation
import ServiceManagement

/// Default browser and login item: what Dia's onboarding step (NewDefaultBrowserController: DefaultBrowserClient,
/// LaunchAtLoginClient) and Arc's "Set as Default Browser" menu item change, and whether the Dock keeps Pesto. Dia's
/// DockClient, which rewrote the Dock's preferences and ran `killall Dock`, is left out: on macOS 26 the Dock didn't
/// always come back (bug-1962), and Arc never touches the Dock.
@MainActor
@Observable
final class SystemIntegration {
    static let shared = SystemIntegration()

    private(set) var isDefaultBrowser = false
    /// The app that opens web links now, when it is not Pesto.
    private(set) var defaultBrowserURL: URL?
    private(set) var isInDock = false
    private(set) var launchesAtLogin = false
    /// The system's "change your default web browser" dialog is up.
    private(set) var isPromptingDefault = false

    var defaultBrowserName: String? {
        defaultBrowserURL.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") }
    }

    private init() {
        refresh()
        // The default browser and login items can change in System Settings while Pesto runs.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshOffMainThread() }
        }
    }

    /// How often each look ran since launch, for the tests (bug-1584), and how often the Dock's and the
    /// login item's ran on the main thread (systemLooksOnMain).
    @ObservationIgnored private(set) var looks = (browser: 0, dock: 0, loginItem: 0)
    @ObservationIgnored private(set) var looksOnMain = (dock: 0, loginItem: 0)

    func refresh() {
        refreshDefaultBrowser()
        looks.dock += 1
        looksOnMain.dock += 1
        let docked = Dock.contains(bundleID: Bundle.main.bundleIdentifier ?? "", in: Dock.persistentApps())
        if isInDock != docked { isInDock = docked }
        looks.loginItem += 1
        looksOnMain.loginItem += 1
        let login = SMAppService.mainApp.status == .enabled
        if launchesAtLogin != login { launchesAtLogin = login }
    }

    /// The same looks for Pesto coming forward and Settings opening, made off the main thread. The login item's status is a round trip to
    /// macOS's background task service (bug-1584), and made on every ⌘Tab back it held the main thread as Pesto came to
    /// the front, where the windows wait for it (Discord, nyx: Pesto took about a second to come forward).
    func refreshOffMainThread() {
        let id = Bundle.main.bundleIdentifier ?? ""
        Task.detached(priority: .userInitiated) { [weak self] in
            let handler = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!)
            let handlerID = handler.flatMap { Bundle(url: $0)?.bundleIdentifier }
            let docked = Dock.contains(bundleID: id, in: Dock.persistentApps())
            let login = SMAppService.mainApp.status == .enabled
            await self?.took(handler: handler, isPesto: handlerID == id, docked: docked, login: login)
        }
    }

    private func took(handler: URL?, isPesto: Bool, docked: Bool, login: Bool) {
        looks.browser += 1
        looks.dock += 1
        looks.loginItem += 1
        setDefaultBrowser(handler, isPesto: isPesto)
        if isInDock != docked { isInDock = docked }
        if launchesAtLogin != login { launchesAtLogin = login }
    }

    /// Only which app opens web links: what the Pesto menu's Set as Default Browser row needs each time the menu opens.
    /// The menu ran the whole `refresh`, and the login item's status is a round trip to macOS's background task
    /// service, which can keep the main thread waiting: the Pesto menu took about three seconds to open on a 2019
    /// MacBook Pro with macOS 15 (bug-1584).
    func refreshDefaultBrowser() {
        looks.browser += 1
        let handler = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!)
        setDefaultBrowser(handler, isPesto: handler.flatMap { Bundle(url: $0)?.bundleIdentifier } == Bundle.main.bundleIdentifier)
    }

    private func setDefaultBrowser(_ handler: URL?, isPesto: Bool) {
        if isDefaultBrowser != isPesto { isDefaultBrowser = isPesto }
        let other = isPesto ? nil : handler
        if defaultBrowserURL != other { defaultBrowserURL = other }
    }

    /// Asks macOS to make Pesto the default browser; the system shows its own
    /// confirmation, and declining it leaves the old browser in place.
    @discardableResult
    func makeDefaultBrowser() async -> Bool {
        refresh()
        guard !isDefaultBrowser, !isPromptingDefault else { return isDefaultBrowser }
        isPromptingDefault = true
        defer { isPromptingDefault = false }
        let app = Bundle.main.bundleURL
        do {
            // One confirmation covers http, https and HTML files; https is asked
            // for separately only if LaunchServices left it behind.
            try await NSWorkspace.shared.setDefaultApplication(at: app, toOpenURLsWithScheme: "http")
            if NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!)?.standardizedFileURL != app.standardizedFileURL {
                try await NSWorkspace.shared.setDefaultApplication(at: app, toOpenURLsWithScheme: "https")
            }
        } catch {
            NSLog("Pesto: default browser not changed: \(error.localizedDescription)")
        }
        refresh()
        return isDefaultBrowser
    }

    /// Gives web links back to `app` (the home page's Switch Back, after a week's try); macOS confirms as for Pesto.
    @discardableResult
    func makeDefaultBrowser(_ app: URL) async -> Bool {
        do {
            try await NSWorkspace.shared.setDefaultApplication(at: app, toOpenURLsWithScheme: "http")
            if NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!)?.standardizedFileURL != app.standardizedFileURL {
                try await NSWorkspace.shared.setDefaultApplication(at: app, toOpenURLsWithScheme: "https")
            }
        } catch {
            NSLog("Pesto: default browser not given back: \(error.localizedDescription)")
        }
        refresh()
        return !isDefaultBrowser
    }

    /// Returns an error message when macOS refused the change.
    @discardableResult
    func setLaunchAtLogin(_ on: Bool) -> String? {
        defer { refresh() }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            if on && SMAppService.mainApp.status == .requiresApproval {
                return "Allow Pesto in System Settings ▸ General ▸ Login Items."
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}

/// The Dock's `persistent-apps` list (com.apple.dock), read only (PestoCore's DockTiles says why: bug-1962).
enum Dock {
    static func persistentApps() -> [[String: Any]] {
        CFPreferencesCopyAppValue("persistent-apps" as CFString, "com.apple.dock" as CFString) as? [[String: Any]] ?? []
    }

    static func contains(bundleID id: String, in apps: [[String: Any]]) -> Bool {
        DockTiles.contains(bundleID: id, in: apps)
    }
}
