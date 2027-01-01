import AppKit
import HashEngine
import SwiftUI

/// Settings ▸ Profiles: each profile, which opens its own page, and New Profile.
struct ProfilesPane: View {
    let nav: SettingsNavigation
    let actions: SettingsActions
    @Environment(SidebarStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsCard {
                ForEach(Array(([nil] + store.profiles.map { Optional($0.id) }).enumerated()), id: \.element) { i, id in
                    if i > 0 { SettingsCardDivider() }
                    row(id)
                }
            }
            SettingsFootnote("Each profile has its own tabs, history, logins and extensions.") {
                Button("New Profile") { actions.newProfile() }
            }
        }
    }

    private func row(_ id: UUID?) -> some View {
        SettingsLinkRow { nav.open(.profile, profile: id) } label: {
            Image(nsImage: ProfileBadge.image(of: id, in: store, side: 20)).accessibilityHidden(true)
            SettingsRowName(store.profileName(id))
            Spacer(minLength: 8)
        }
        .accessibilityLabel(store.profileName(id))
    }
}

/// A row that goes somewhere: the whole of it is the button, with a › at its end.
struct SettingsLinkRow<Label: View>: View {
    var symbol = "chevron.right"
    let action: () -> Void
    @ViewBuilder let label: Label
    @State private var hovered = false

    init(symbol: String = "chevron.right", action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.symbol = symbol
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: SettingsMetrics.rowGap) {
                label
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.settingsFaint)
            }
            .padding(.horizontal, SettingsMetrics.cardRowInset)
            .frame(maxWidth: .infinity, minHeight: SettingsMetrics.cardRowHeight, alignment: .leading)
            .background(Color(nsColor: SettingsPalette.hoveredRow).opacity(hovered ? 1 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

/// One profile's page: its colour, its search engine and the ones added for every profile, how long its tabs stay, its
/// languages, and Chromium's pages for its data. Default can't be deleted.
struct ProfileDetailPane: View {
    let nav: SettingsNavigation
    let actions: SettingsActions
    @Environment(SidebarStore.self) private var store
    /// Bumped when the spell check switch writes Chromium's pref, so the row reads it again (bug-715).
    @State private var spellCheckChanges = 0

    /// nil is Default, and a profile that is gone.
    private var profileID: UUID? { store.profile(nav.profile)?.id }

    var body: some View {
        detail(for: profileID)
            .id("\(profileID?.uuidString ?? "default")-\(nav.shown)")  // read again each time Settings comes up: Chromium's page may have changed them
    }

    private func detail(for profileID: UUID?) -> some View {
        // This profile's own timer, as in Arc (bug-693).
        let archive = Binding<AutoArchiveChoice>(
            get: { store.settings.autoArchive(profileID: profileID) },
            set: { store.settings.setAutoArchive($0, profileID: profileID, otherProfiles: store.profiles.map(\.id)) })
        let times: [(String, AutoArchiveChoice)] = AutoArchiveThreshold.allCases.map { ($0.label, AutoArchiveChoice.after($0)) } + [("Never", .never)]
        return VStack(alignment: .leading, spacing: 0) {
            if let list = store.list(ofProfile: profileID) {
                SettingsHeader("Look")
                SettingsCard {
                    SettingsCardRow { SettingsRowName("Color") } trailing: { colors(list) }
                }
            }
            SettingsHeader("Search").padding(.top, SettingsMetrics.sectionGap)
            SettingsCard {
                SettingsCardRow { SettingsRowName("Search engine") } trailing: { SearchEnginePicker(store: store, profileID: profileID) }
                // The engines added here, for every profile (CustomSearchEngine).
                CustomSearchEngineRows(store: store, profileID: profileID)
                SettingsCardDivider()
                SettingsLinkRow(symbol: "arrow.up.right") { actions.openProfilePage(SearchEngines.settingsPage, profileID) } label: {
                    SettingsRowName("Every search engine and site search")
                    Spacer(minLength: 8)
                }
            }
            SettingsHeader("Tabs and documents").padding(.top, SettingsMetrics.sectionGap)
            SettingsCard {
                SettingsCardRow { SettingsRowName("Archive tabs after") } trailing: {
                    SettingsMenuPicker("Archive tabs after", options: times, selection: archive, separatorBefore: .never)
                }
                if let list = store.list(ofProfile: profileID), offersContainers(list) {
                    SettingsCardDivider()
                    // ⌘T's, the command bar's and links from other apps (bug-1749).
                    SettingsCardRow { SettingsRowName("Default container", detail: "New tabs open in it.") } trailing: { containers(list) }
                }
                SettingsCardDivider()
                // The app the command bar's "New …" command opens (bug-375).
                SettingsCardRow { SettingsRowName("New documents") } trailing: { documentPicker(profileID) }
            }
            SettingsHeader("Language").padding(.top, SettingsMetrics.sectionGap)
            SettingsCard {
                languageRow(profileID: profileID)
                SettingsCardDivider()
                spellCheckRow(profileID: profileID)
            }
            SettingsHeader("Data").padding(.top, SettingsMetrics.sectionGap)
            SettingsCard {
                ForEach(Array(Self.dataPages.enumerated()), id: \.offset) { i, page in
                    if i > 0 { SettingsCardDivider() }
                    SettingsLinkRow(symbol: "arrow.up.right") { actions.openProfilePage(page.url, profileID) } label: {
                        SettingsRowName(page.title)
                        Spacer(minLength: 8)
                    }
                }
            }
            HStack(spacing: 8) {
                // Arc renames every profile, its default one too (bug-666).
                Button("Rename") { rename(profileID) }
                if let p = store.profile(profileID) {
                    Button("Delete") { delete(p) }
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 2)
            .padding(.top, SettingsMetrics.sectionGap)
        }
        .disabled(store.profilePath(profile: profileID) == nil && profileID != nil)
    }

    /// The Chromium page each opens.
    static let dataPages: [(title: String, url: String)] = [
        ("Privacy and Security", "chrome://settings/privacy"),
        ("Passwords", "chrome://password-manager/passwords"),
        ("Credit Cards", "chrome://settings/payments"),
        ("Notifications", "chrome://settings/content/notifications"),
        ("Clear Browsing Data", BrowsingDataClear.pageURL),
    ]

    /// The profile's colour: Dia's eight, its own ringed.
    private func colors(_ list: Space) -> some View {
        HStack(spacing: 8) {
            ForEach(SpaceColor.allCases, id: \.self) { c in
                let own = c == SpaceColor(theme: list.theme)
                Button {
                    guard var now = store.space(list.id) else { return }
                    now.theme = c.theme
                    store.updateSpace(now)
                } label: {
                    Circle().fill(Color(hex: c.hex)).frame(width: 16, height: 16)
                        .overlay { Circle().strokeBorder(Color.primary.opacity(own ? 0.85 : 0), lineWidth: 1.5).padding(-3.5) }
                        .frame(width: 22, height: 22).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(c.name)
                .accessibilityLabel(c.name)
                .accessibilityAddTraits(own ? [.isSelected] : [])
            }
        }
    }

    private func offersContainers(_ list: Space) -> Bool {
        SpaceContainerRule.offers(spaceProfile: list.profileID, incognito: false, enabled: store.settings.tabContainersEnabled)
            && !store.containers(forSpace: list.id).isEmpty
    }

    private func containers(_ list: Space) -> some View {
        let now = SpaceContainerRule.defaultContainer(list.defaultContainerID, spaceProfile: list.profileID, incognito: false, in: store.tabContainers)
        let options: [(String, UUID?)] = [("None", nil)] + store.containers(forSpace: list.id).map { ($0.name, Optional($0.id)) }
        return SettingsMenuPicker("Default container", options: options,
                                  selection: Binding(get: { now }, set: { store.setDefaultContainer($0, forSpace: list.id) }))
    }

    private func documentPicker(_ profileID: UUID?) -> some View {
        let app = Binding<NewDocumentApp?>(
            get: { store.settings.newDocumentApp(profileID: profileID) },
            set: { store.settings.setNewDocumentApp($0, profileID: profileID) })
        let apps: [(String, NewDocumentApp?)] = [("None", nil)] + NewDocumentApp.allCases.map { ($0.name, $0) }
        return SettingsMenuPicker("New documents", options: apps, selection: app)
    }

    private func languageRow(profileID: UUID?) -> some View {
        let summary = BrowserLanguages.summary(languages(profileID: profileID))
        return SettingsCardRow {
            SettingsRowName("Website languages", detail: summary.isEmpty ? "Chromium’s default languages" : summary)
        } trailing: {
            Button("Change") { actions.openProfilePage(BrowserLanguages.settingsPage, profileID) }
                .help("Open Chromium’s language settings for this profile.")
        }
    }

    /// Chromium's "Spell check" (chrome://settings/languages), per profile: off, text fields stop
    /// underlining words their languages don't know (bug-715).
    private func spellCheckRow(profileID: UUID?) -> some View {
        let path = store.profilePath(profile: profileID)
        _ = spellCheckChanges
        let on = Binding<Bool>(
            get: { SpellCheckSetting.isOn(profilePath: path) },
            set: { SpellCheckSetting.set($0, profilePath: path); spellCheckChanges += 1 })
        return SettingsCardRow {
            SettingsRowName("Check spelling while typing", detail: "In the languages above.")
        } trailing: {
            Toggle("Check spelling while typing", isOn: on).settingsSwitch().labelsHidden()
        }
    }

    /// What Chromium holds for the profile now, else what its Preferences file saved (a profile no
    /// page has loaded in since launch).
    private func languages(profileID: UUID?) -> [String] {
        let path = store.profilePath(profile: profileID)
        if let json = HashEngineRuntime.preference(BrowserLanguages.pref, forProfile: path) {
            return BrowserLanguages.codes(json)
        }
        let folder = path.map { URL(fileURLWithPath: $0) } ?? AppPaths.chromiumCache.appendingPathComponent("Default")
        return (try? Data(contentsOf: folder.appendingPathComponent("Preferences")))
            .flatMap(BrowserLanguages.codes(preferencesFile:)) ?? []
    }

    private func rename(_ id: UUID?) {
        guard let window = AppDialog.parentWindow else { return }
        let dialog = AppDialog(title: "Rename Profile", actions: [DialogAction("Rename"), .cancel], input: store.profileName(id),
                               inputLetter: ToastMessage.initial(store.profileName(id)), placeholder: "Profile name", requiresInput: true)
        dialog.present(over: window) { response in
            guard response == .alertFirstButtonReturn, let name = dialog.input else { return }
            store.renameProfile(id, to: name)
        }
    }

    private func delete(_ profile: BrowserProfile) {
        guard let window = AppDialog.parentWindow else { return }
        guard !actions.profileInUse(profile.id) else {
            AppDialog(title: "“\(profile.name)” is still open", message: "Close its Incognito, Blank and Little Windows first.",
                      picture: .letter(ToastMessage.initial(profile.name))).present(over: window) { _ in }
            return
        }
        let dialog = AppDialog(title: "Delete “\(profile.name)”?",
                               message: "Its tabs, history, cookies and logins are deleted for good.",
                               actions: [DialogAction("Delete Profile", role: .destructive), .cancel], picture: .letter(ToastMessage.initial(profile.name)))
        dialog.present(over: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            store.deleteProfile(profile.id)
            nav.forget(profile: profile.id)
        }
    }
}
