import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Installed unpacked extensions in Dia's card idiom, with the add/manage buttons under the
/// card the way Dia places "Advanced Settings" under its Privacy card, then the Live Folder plugins.
struct ExtensionsPane: View {
    let actions: SettingsActions
    @Environment(SidebarStore.self) private var store
    // The app's one store: a share made here reaches the toolbar and Chrome at once (bug-595).
    @State private var extensions = ExtensionStore.shared
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if extensions.entries.isEmpty {
                SettingsHeader("Installed extensions")
                SettingsCard {
                    SettingsCardRow {
                        SettingsMessage(text: "No extensions yet. Add one from the Chrome Web Store.")
                    } trailing: { EmptyView() }
                }
            }
            // Shared across Profiles, then each profile's own, then Pesto's own copies (bug-595's follow-up). Each
            // title after the first has a section's gap above it, the gap that Side panels and Live folder plugins get further down
            // the pane; the first has the pane's.
            ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
                SettingsHeader(section.title)
                    .padding(.top, index == 0 ? 0 : SettingsMetrics.sectionGap)
                SettingsCard {
                    ForEach(Array(section.rows.enumerated()), id: \.offset) { i, row in
                        if i > 0 { SettingsCardDivider() }
                        if let e = extensions.entries.first(where: { $0.extensionID == row.id }) {
                            extensionRow(e, section: section.kind, profile: row.profile)
                        }
                    }
                }
            }
            if let error { SettingsMessage(text: error, isError: true).padding(.top, 10) }
            SettingsMessage(text: store.settings.chromeEngine
                            ? (extensions.needsRestart ? "Restart Pesto to apply the change." : "Extensions load when Pesto starts.")
                            : "Extensions need Advanced ▸ Extensions and DevTools.").padding(.horizontal, 2).padding(.top, 10)
            HStack(spacing: 8) {
                Button("Add Unpacked Extension…") { addExtension() }
                // A signed package through Chrome's own installer, which checks it and keeps its updates (bug-1065).
                Button("Install from .crx File…") { installCrx() }
                    .disabled(!store.settings.chromeEngine)
                Button("Chrome’s Extension Manager") { actions.openURL("chrome://extensions") }
                    .disabled(!store.settings.chromeEngine)
                Spacer(minLength: 0)
            }
            .padding(.top, 10)
            // Live Folder plugins have no Arc tab either: they sit under the extensions.
            PluginsPane().padding(.top, SettingsMetrics.sectionGap)
        }
        .onAppear { extensions.reload() }
    }

    private var sections: [ExtensionsLayout.Section] {
        ExtensionsLayout.sections(
            items: extensions.entries.map {
                ExtensionsLayout.Item(id: $0.extensionID, name: $0.name, installedByChrome: $0.managedByChrome, profiles: $0.profiles)
            },
            shares: extensions.shares, allProfiles: profiles.map(\.folder), names: names)
    }

    private var names: [String: String] { Dictionary(profiles.map { ($0.folder, $0.name) }, uniquingKeysWith: { a, _ in a }) }

    @ViewBuilder
    private func extensionRow(_ e: ExtensionStore.Entry, section: ExtensionsLayout.Kind, profile: String?) -> some View {
        SettingsCardRow {
            HStack(spacing: SettingsMetrics.rowGap) {
                logo(e)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(e.name).textLine(13, 18, weight: .medium).lineLimit(1)
                        Text(e.version).textLine(12, 16).foregroundStyle(Color.settingsFaint).lineLimit(1)
                    }
                    if !e.description.isEmpty {
                        Text(e.description).textLine(12, 16).foregroundStyle(Color.settingsFaint).lineLimit(2)
                    }
                    switch section {
                    case .shared:
                        Text(profilesLine(e)).textLine(12, 16).foregroundStyle(Color.settingsFaint)
                        if let home = ExtensionsLayout.homeLine(e.extensionID, shares: extensions.shares, names: names) {
                            Text(home).textLine(12, 16).foregroundStyle(Color.settingsFaint)
                        }
                    case .pestoCopies:
                        // Which profiles load Pesto's copy (bug-595).
                        Text(profilesLine(e)).textLine(12, 16).foregroundStyle(Color.settingsFaint)
                    case .profile:
                        EmptyView()
                    }
                }
            }
        } trailing: {
            switch section {
            case .shared:
                if ExtensionStore.canShareData {
                    Toggle("Turn \(e.name) on or off in every profile it is shared with",
                           isOn: Binding(get: { extensions.shares.isOn(e.extensionID) }, set: { extensions.setSharedOn(e, $0) }))
                        .labelsHidden().settingsSwitch()
                        .help("On or off in every profile it is shared with")
                }
                profilesMenu(e)
                Button("Remove…") { confirmRemoveShared(e) }
            case .profile(let folder):
                if e.fromWebStore && ExtensionStore.canShare {
                    Button(ExtensionStore.canShareData ? "Share across Profiles…" : "Share…") {
                        if ExtensionStore.canShareData { pickProfiles(e, home: folder) } else { confirmShare(e) }
                    }
                }
                Button("Remove…") { openRemovalPage(e, profile: folder) }
            case .pestoCopies:
                Button("Remove") { extensions.remove(e) }
            }
        }
    }

    /// The extension's logo, as chrome://extensions shows it; a puzzle piece for one without icons.
    private func logo(_ e: ExtensionStore.Entry) -> some View {
        let side = CGFloat(ExtensionIcons.settingsPoints)
        return Group {
            if let logo = e.logo {
                Image(nsImage: logo).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "puzzlepiece.extension").font(.system(size: 18)).foregroundStyle(Color.settingsFaint)
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }

    /// chrome://extensions in the profile whose own install this is (bug-842), where its Remove removes it from that one.
    private func openRemovalPage(_ e: ExtensionStore.Entry, profile folder: String) {
        actions.openProfilePage("chrome://extensions/?id=\(e.extensionID)", store.profiles.first { $0.directoryName == folder }?.id)
    }

    // MARK: Shared extensions (bug-595)

    /// Profile folders, Default first, with the names Pesto shows for them.
    private var profiles: [(folder: String, name: String)] {
        [("Default", store.profileName(nil))] + store.profiles.map { ($0.directoryName, $0.name) }
    }

    private func profilesLine(_ e: ExtensionStore.Entry) -> String { extensions.profilesLine(for: e, profiles: profiles) }

    /// A checkmark for each profile the shared extension belongs in; the last one can't be taken out (that is Remove).
    private func profilesMenu(_ e: ExtensionStore.Entry) -> some View {
        let folders = profiles.map(\.folder)
        let shares = extensions.shares
        let home = shares.home(of: e.extensionID)
        let canStop = home == nil || shares.canStopSharing(e.extensionID, allProfiles: folders)
        var items: [SettingsPopup.Item] = [], acts: [() -> Void] = []
        for p in profiles {
            let included = shares.profiles(of: e.extensionID, allProfiles: folders).contains(p.folder)
            items.append(.init(title: p.folder == home ? "\(p.name) (its settings)" : p.name, isOn: included,
                               isEnabled: !included || shares.canExclude(e.extensionID, profile: p.folder, allProfiles: folders)))
            acts.append { if included { confirmExclude(e, profile: p) } else { confirmInclude(e, profile: p) } }
        }
        // With one profile's data, sharing stops once that profile is the only one left: it keeps its own.
        items.append(.init(title: canStop ? "Stop Sharing" : "Stop Sharing (uncheck the other profiles first)", starts: true, isOn: false, isEnabled: canStop))
        acts.append { extensions.stopSharing(e) }
        return SettingsMenuPicker(label: "Profiles for \(e.name)", items: items, selection: 0, value: "Profiles") { acts[$0]() }.fixedSize()
    }

    /// "Share across Profiles…": which profiles get the extension set up in `home`.
    private func pickProfiles(_ e: ExtensionStore.Entry, home: String) {
        guard let window = AppDialog.parentWindow else { return }
        DialogPanel.present(over: window) { close in
            ShareAcrossProfilesSheet(entry: e, home: home, profiles: profiles) { picked in
                close()
                // Once this one is off the window: it may ask about a profile that has its own.
                if let picked { DispatchQueue.main.async { confirmShare(e, home: home, profiles: picked) } }
            }
        }
    }

    private func confirmShare(_ e: ExtensionStore.Entry) {
        guard let window = AppDialog.parentWindow else { return }
        AppDialog(title: "Share “\(e.name)” with every profile?",
                  message: "Pesto installs it from the Chrome Web Store in each of your profiles, and in profiles you make later. "
                    + "Each profile keeps its own settings for it.\n\nChrome’s extension manager then shows it as managed by Pesto: "
                    + "choose its profiles or remove it here, in Settings.",
                  actions: [DialogAction("Share"), .cancel], icon: .tile("puzzlepiece.extension", .blue)).present(over: window) { response in
            if response == .alertFirstButtonReturn { extensions.share(e) }
        }
    }

    /// "Share across Profiles…" picked `picked`: a profile that has its own install already is asked about first,
    /// because it uses `home`'s settings and sign-in for it from now on.
    private func confirmShare(_ e: ExtensionStore.Entry, home: String, profiles picked: [String]) {
        let replaced = SharedExtensions.replacedInstalls(home: home, profiles: picked, installedIn: e.profiles ?? [])
        guard !replaced.isEmpty, let window = AppDialog.parentWindow else {
            extensions.share(e, from: home, with: picked)
            return
        }
        let homeName = names[home] ?? home
        let list = replaced.map { names[$0] ?? $0 }
        AppDialog(title: "Use \(homeName)’s “\(e.name)” in \(Self.joined(list))?",
                  message: "\(Self.joined(list)) \(list.count == 1 ? "has" : "have") “\(e.name)” already, with \(list.count == 1 ? "its" : "their") own "
                    + "settings and sign-in. While it’s shared, \(list.count == 1 ? "it uses" : "they use") \(homeName)’s instead. "
                    + "Websites’ cookies and logins stay each profile’s own.",
                  actions: [DialogAction("Share"), .cancel], icon: .tile("puzzlepiece.extension", .blue)).present(over: window) { response in
            if response == .alertFirstButtonReturn { extensions.share(e, from: home, with: picked) }
        }
    }

    /// A profile's checkmark put back under a shared extension. One with its own install is asked about, as in Share.
    private func confirmInclude(_ e: ExtensionStore.Entry, profile: (folder: String, name: String)) {
        guard let home = extensions.shares.home(of: e.extensionID), e.profiles?.contains(profile.folder) == true,
              let window = AppDialog.parentWindow else {
            extensions.setShared(e, profile: profile.folder, included: true)
            return
        }
        let homeName = names[home] ?? home
        AppDialog(title: "Use \(homeName)’s “\(e.name)” in \(profile.name)?",
                  message: "\(profile.name) has “\(e.name)” already, with its own settings and sign-in. While it’s shared, it uses "
                    + "\(homeName)’s instead.",
                  actions: [DialogAction("Share"), .cancel], icon: .tile("puzzlepiece.extension", .blue)).present(over: window) { response in
            if response == .alertFirstButtonReturn { extensions.setShared(e, profile: profile.folder, included: true) }
        }
    }

    /// "A", "A and B", "A, B and C".
    static func joined(_ names: [String]) -> String {
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }

    private func confirmExclude(_ e: ExtensionStore.Entry, profile: (folder: String, name: String)) {
        guard let window = AppDialog.parentWindow else { return }
        AppDialog(title: "Remove “\(e.name)” from \(profile.name)?",
                  message: "It will be removed from that profile, with its data there. Its other profiles keep it.",
                  actions: [DialogAction("Remove", role: .destructive), .cancel], icon: .tile("puzzlepiece.extension", .red)).present(over: window) { response in
            if response == .alertFirstButtonReturn { extensions.setShared(e, profile: profile.folder, included: false) }
        }
    }

    private func confirmRemoveShared(_ e: ExtensionStore.Entry) {
        guard let window = AppDialog.parentWindow else { return }
        AppDialog(title: "Remove “\(e.name)”?",
                  message: ExtensionRemoval.message(isShared: true, isPestoCopy: false, profileCount: e.profiles?.count),
                  actions: [DialogAction("Remove", role: .destructive), .cancel], icon: .tile("puzzlepiece.extension", .red)).present(over: window) { response in
            if response == .alertFirstButtonReturn { extensions.removeShared(e) }
        }
    }

    private func installCrx() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        if let crx = UTType(filenameExtension: "crx") { panel.allowedContentTypes = [crx] }
        panel.prompt = "Install"
        panel.message = "Choose a signed extension package (.crx). Pesto asks before adding it."
        if panel.runModal() == .OK, let url = panel.url { error = actions.installCrx(url) }
    }

    private func addExtension() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Add"
        panel.message = "Choose an unpacked extension folder (it holds manifest.json)."
        if panel.runModal() == .OK, let url = panel.url {
            do { try extensions.add(folder: url); error = nil } catch { self.error = error.localizedDescription }
        }
    }
}
