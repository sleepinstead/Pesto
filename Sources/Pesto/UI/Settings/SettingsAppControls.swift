import AppKit
import SwiftUI

/// The controls whose value isn't in `AppSettings`: the Mac's, Chromium's, a profile's.
@MainActor
enum SettingsAppControls {
    static func make(_ control: SettingsAppControl, row: SettingsRow, context: SettingsContext) -> (NSView, (AppSettings) -> Void) {
        switch control {
        case .defaultBrowser: return defaultBrowser(row)
        case .openAtLogin: return openAtLogin(row, context)
        case .searchEngine: return searchEngine(context)
        case .shareFavorites:
            let v = SettingsSwitch(label: row.title)
            v.changed = { context.store.setFavoritesShared($0) }
            return (v, { v.isOn = $0.sharedFavorites })
        case .secureDNS: return secureDNS(row)
        case .passkeys: return passkeys()
        case .protectedMedia: return protectedMedia(row)
        case .softwareUpdate: return softwareUpdate()
        case .toolbarButtons: return (NSView(), { _ in })   // SettingsCardView draws a row for each
        }
    }

    /// Follows an observable for as long as the control lives.
    private static func follow(_ owner: NSView, _ show: @escaping () -> Void) {
        let gate = ObservationGate()
        objc_setAssociatedObject(owner, &gateKey, gate, .OBJC_ASSOCIATION_RETAIN)
        func sync() { gate.track(show) { [weak owner] in if owner != nil { sync() } } }
        sync()
    }
    private static var gateKey = 0

    private static func defaultBrowser(_ row: SettingsRow) -> (NSView, (AppSettings) -> Void) {
        let system = SystemIntegration.shared
        let button = FlatButton("Make Default") { Task { await system.makeDefaultBrowser() } }
        let state = SettingsRowView.valueLabel("Pesto")
        let v = SettingsTrailing([state, button])
        follow(v) { [weak v] in
            state.isHidden = !system.isDefaultBrowser
            button.isHidden = system.isDefaultBrowser
            button.title = system.isPromptingDefault ? "Confirm in the Dialog" : "Make Default"
            v?.changed()
        }
        return (v, { _ in })
    }

    private static func openAtLogin(_ row: SettingsRow, _ context: SettingsContext) -> (NSView, (AppSettings) -> Void) {
        let system = SystemIntegration.shared
        let v = SettingsSwitch(label: row.title)
        v.changed = { [weak v] on in
            guard let problem = system.setLaunchAtLogin(on) else { return }
            v?.isOn = system.launchesAtLogin
            if let window = v?.window { AppDialog(title: "Pesto couldn’t change this", message: problem, picture: .problem).present(over: window) { _ in } }
        }
        follow(v) { [weak v] in v?.isOn = system.launchesAtLogin }
        return (v, { _ in })
    }

    /// The engine of the profile the space in front uses.
    private static func searchEngine(_ context: SettingsContext) -> (NSView, (AppSettings) -> Void) {
        let v = NSHostingView(rootView: context.hosted(CurrentSearchEngine()))
        v.sizingOptions = [.intrinsicContentSize]
        return (v, { _ in })
    }

    private struct CurrentSearchEngine: View {
        @Environment(SidebarStore.self) private var store
        var body: some View { SearchEnginePicker(store: store, profileID: store.focusedSpace.profileID).fixedSize() }
    }

    private static func secureDNS(_ row: SettingsRow) -> (NSView, (AppSettings) -> Void) {
        let dns = SecureDNSSetting.shared
        let choices = SecureDNSMenu.choices
        let v = SettingsPopup(label: row.title)
        v.picked = { [weak v] i in
            let choice = choices[i].choice
            if choice == .custom { return askForCustomDNS(over: v?.window) }
            if let prefs = SecureDNSPrefs(choice), !dns.apply(prefs) { fail(over: v?.window) }
        }
        follow(v) { [weak v] in
            guard let v else { return }
            let now = dns.prefs?.choice ?? .automatic
            v.items = choices.map { .init(title: $0.title, help: $0.help, starts: $0.starts) }
            v.selection = choices.firstIndex { $0.choice == now } ?? 0
            v.isEnabled = dns.prefs != nil && !dns.isManaged
            v.toolTip = dns.isManaged ? "Set by your organization." : dns.inEffect?.summary
        }
        // Read when a page comes up: Chromium's own settings page changes it too.
        return (v, { [weak v] _ in
            v?.isEnabled = dns.prefs != nil && !dns.isManaged
        })
    }

    private static func askForCustomDNS(over window: NSWindow?) {
        guard let window else { return }
        let dns = SecureDNSSetting.shared
        let now = dns.prefs?.choice == .custom ? dns.prefs?.templates ?? "" : ""
        let dialog = AppDialog(title: "Use your own DNS provider", message: "Enter its DNS over HTTPS address.",
                               actions: [DialogAction("Use Provider"), .cancel], input: now, inputLabel: "Address", placeholder: "https://dns.example/dns-query", requiresInput: true, picture: .glyph(.network))
        dialog.present(over: window) { [weak window] response in
            guard response == .alertFirstButtonReturn, let typed = dialog.input else { return }
            guard let prefs = SecureDNSPrefs(.custom, custom: typed) else {
                return fail("That isn’t a DNS over HTTPS address", "It starts with https://, like https://dns.example/dns-query.", over: window)
            }
            if !dns.apply(prefs) { fail(over: window) }
        }
    }

    private static func fail(_ title: String = "Pesto couldn’t change secure DNS", _ message: String = "Try again after you restart Pesto.", over window: NSWindow?) {
        guard let window else { return }
        // After the dialog that asked has gone.
        DispatchQueue.main.async { AppDialog(title: title, message: message, picture: .problem).present(over: window) { _ in } }
    }

    private static func softwareUpdate() -> (NSView, (AppSettings) -> Void) {
        let updater = AppUpdater.shared
        let button = FlatButton("Check Now") { updater.press() }
        let state = SettingsRowView.valueLabel("")
        let v = SettingsTrailing([state, button])
        follow(v) { [weak v] in
            state.stringValue = updater.state.status(running: SettingsActions.version, last: updater.lastChecked, now: Date())
            button.title = updater.state.button
            button.isEnabled = !updater.state.isBusy
            v?.changed()
        }
        return (v, { _ in })
    }

    private static func protectedMedia(_ row: SettingsRow) -> (NSView, (AppSettings) -> Void) {
        let module = ProtectedMediaModule.shared
        let toggle = SettingsSwitch(label: row.title), state = SettingsRowView.valueLabel("")
        let v = SettingsTrailing([state, toggle])
        toggle.changed = { [weak v, weak toggle] on in
            module.turn(on: on, over: v?.window)
            toggle?.isOn = module.state.isOn
        }
        follow(v) { [weak v] in
            state.stringValue = module.state.status
            state.isHidden = module.state.status.isEmpty
            toggle.isOn = module.state.isOn
            v?.changed()
        }
        return (v, { _ in })
    }

    private static func passkeys() -> (NSView, (AppSettings) -> Void) {
        let service = PasskeyAccessService.shared
        let button = FlatButton("Allow") { service.access.action.map(service.perform) }
        let state = SettingsRowView.valueLabel("")
        let v = SettingsTrailing([state, button])
        follow(v) { [weak v] in
            let action = service.access.action
            button.isHidden = action == nil
            button.title = action == .ask ? "Allow" : "Open System Settings"
            button.isEnabled = !service.isAsking
            state.isHidden = action != nil
            state.stringValue = service.access == .allowed ? "Allowed" : "Not available"
            v?.toolTip = service.access.explanation
            v?.changed()
        }
        return (v, { _ in })
    }

    /// What may have changed outside Pesto, read when Settings opens or Pesto comes forward. macOS is asked off the main
    /// thread: Settings waited for its answers, about 70 ms and more on a busy Mac, before it showed anything.
    static func readAgain() {
        SystemIntegration.shared.refreshOffMainThread()
        SecureDNSSetting.shared.refresh()
        PasskeyAccessService.shared.refreshOffMainThread()
    }
}
