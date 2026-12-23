import AppKit
import PestoEngine
import SwiftUI

/// Settings ▸ Profiles: each profile with how many spaces use it, which opens its own page, and Create Profile….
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
            HStack(alignment: .firstTextBaseline) {
                Text("Each profile has its own history, logins, cookies and extensions.").font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer(minLength: 12)
                Button("Create Profile…") { actions.newProfile() }
            }
            .padding(.leading, SettingsMetrics.cardRowInset)
            .padding(.top, 12)
        }
    }

    private func row(_ id: UUID?) -> some View {
        let spaces = store.spaces(usingProfile: id)
        return SettingsLinkRow { nav.open(.profile, profile: id) } label: {
            Image(systemName: "person.crop.circle.fill").font(.system(size: 18)).foregroundStyle(.secondary).frame(width: 20)
            Text(store.profileName(id)).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 8)
            Text(spaces.isEmpty ? "Not in use" : spaces.count <= 2 ? spaces.map(\.title).joined(separator: ", ") : "\(spaces.count) spaces")
                .font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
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
            HStack(spacing: 8) {
                label
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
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

/// One profile's page: its search engine and the ones added for every profile, how long its tabs stay, where its
/// downloads go, its languages, and Chromium's pages for its data. Default can't be deleted, nor one a space uses.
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
            SettingsHeader("Search")
            SettingsCard {
                SettingsCardRow { SettingsRowName("Search engine", icon: SettingsIcon("magnifyingglass", .orange)) } trailing: { SearchEnginePicker(store: store, profileID: profileID) }
                // The engines added here, for every profile (CustomSearchEngine).
                CustomSearchEngineRows(store: store, profileID: profileID)
                SettingsCardDivider()
                SettingsLinkRow(symbol: "arrow.up.right") { actions.openProfilePage(SearchEngines.settingsPage, profileID) } label: {
                    SettingsRowName("Every search engine and site search", icon: SettingsIcon("list.bullet", .orange))
                    Spacer(minLength: 8)
                }
            }
            SettingsHeader("Tabs and files").padding(.top, 28)
            SettingsCard {
                SettingsCardRow { SettingsRowName("Archive tabs after", icon: SettingsIcon("archivebox.fill", .blue)) } trailing: {
                    SettingsMenuPicker("Archive tabs after", options: times, selection: archive, separatorBefore: .never)
                }
                SettingsCardDivider()
                SettingsCardRow { SettingsRowName("Download location", icon: SettingsIcon("arrow.down", .blue)) } trailing: { downloadPicker(profileID) }
                SettingsCardDivider()
                // The app the command bar's "New …" command opens (bug-375).
                SettingsCardRow { SettingsRowName("New documents", icon: SettingsIcon("doc.fill", .blue)) } trailing: { documentPicker(profileID) }
            }
            SettingsHeader("Language").padding(.top, 28)
            SettingsCard {
                languageRow(profileID: profileID)
                SettingsCardDivider()
                spellCheckRow(profileID: profileID)
            }
            SettingsHeader("Data").padding(.top, 28)
            SettingsCard {
                ForEach(Array(Self.dataPages.enumerated()), id: \.offset) { i, page in
                    if i > 0 { SettingsCardDivider() }
                    SettingsLinkRow(symbol: "arrow.up.right") { actions.openProfilePage(page.url, profileID) } label: {
                        SettingsRowName(page.title, icon: SettingsIcon(page.symbol, page.color))
                        Spacer(minLength: 8)
                    }
                }
            }
            HStack(spacing: 8) {
                // Arc renames every profile, its default one too (bug-666).
                Button("Rename…") { rename(profileID) }
                if let p = store.profile(profileID) {
                    let used = !store.spaces(usingProfile: p.id).isEmpty
                    Button("Delete…") { delete(p) }
                        .disabled(used)
                        .help(used ? "Give its spaces another profile first." : "")
                }
                Spacer(minLength: 0)
                if profileID == nil, ArcProfileRebuilder.isAvailable {
                    // Spaces an Arc import left on Default, back on their Arc profiles (bug-131).
                    Button("Rebuild from Arc…") { actions.rebuildArcProfiles() }
                        .help("Put spaces imported from Arc back on the profiles they use in Arc, with their sign-ins and extensions.")
                }
            }
            .padding(.leading, SettingsMetrics.cardRowInset)
            .padding(.top, 20)
        }
        .disabled(store.profilePath(profile: profileID) == nil && profileID != nil)
    }

    /// The Chromium page each opens and the colour of its tile.
    static let dataPages: [(title: String, symbol: String, color: SettingsRow.Tile.Color, url: String)] = [
        ("Privacy and Security", "lock.fill", .blue, "chrome://settings/privacy"),
        ("Passwords", "key.fill", .green, "chrome://password-manager/passwords"),
        ("Credit Cards", "creditcard.fill", .yellow, "chrome://settings/payments"),
        ("Notifications", "bell.fill", .orange, "chrome://settings/content/notifications"),
        ("Clear Browsing Data", "trash.fill", .red, BrowsingDataClear.pageURL),
    ]

    private enum DownloadChoice: Hashable { case folder, ask, other }

    private func downloadPicker(_ profileID: UUID?) -> some View {
        let location = store.settings.downloadLocation(profileID: profileID)
        let folder = DownloadDestinations.folder(profileID: profileID)
        let name = store.profileName(profileID)
        let choice = Binding<DownloadChoice>(
            get: { location.askWhereToSave ? .ask : .folder },
            set: { picked in
                var l = store.settings.downloadLocation(profileID: profileID)
                switch picked {
                case .folder: l.askWhereToSave = false
                case .ask: l.askWhereToSave = true
                case .other:
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    panel.canCreateDirectories = true
                    panel.directoryURL = folder
                    panel.prompt = "Select"
                    panel.message = "Choose where \(name) saves downloaded files."
                    guard panel.runModal() == .OK, let url = panel.url else { return }
                    l.folder = url.standardizedFileURL.path == DownloadDestinations.downloadsFolder.standardizedFileURL.path ? nil : url.path
                    l.askWhereToSave = false
                    // A new folder is where the save panel starts too, as Chrome's does (bug-1091).
                    l.lastSaveFolder = nil
                }
                store.settings.setDownloadLocation(l, profileID: profileID)
            })
        return SettingsMenuPicker("Download location",
                                  options: [(FileManager.default.displayName(atPath: folder.path), DownloadChoice.folder), ("Other…", .other),
                                            ("Ask for each file", .ask)],
                                  selection: choice, separatorBefore: .ask)
            .help(folder.path)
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
        let hasSpace = !store.spaces(usingProfile: profileID).isEmpty
        return SettingsCardRow {
            SettingsRowName("Website languages", detail: summary.isEmpty ? "Chromium’s default languages" : summary,
                            icon: SettingsIcon("globe", .teal))
        } trailing: {
            Button("Change…") { actions.openProfilePage(BrowserLanguages.settingsPage, profileID) }
                .disabled(!hasSpace)
                .help(hasSpace ? "Open Chromium’s language settings for this Profile." : "Set this Profile on a Space first.")
        }
    }

    /// Chromium's "Spell check" (chrome://settings/languages), per profile: off, text fields stop
    /// underlining words their languages don't know (bug-715).
    private func spellCheckRow(profileID: UUID?) -> some View {
        let path = store.profilePath(profile: profileID)
        let hasSpace = !store.spaces(usingProfile: profileID).isEmpty
        _ = spellCheckChanges
        let on = Binding<Bool>(
            get: { SpellCheckSetting.isOn(profilePath: path) },
            set: { SpellCheckSetting.set($0, profilePath: path); spellCheckChanges += 1 })
        return SettingsCardRow {
            SettingsRowName("Check spelling while typing", detail: "In the languages above.", icon: SettingsIcon("textformat.abc", .teal))
        } trailing: {
            Toggle("Check spelling while typing", isOn: on).settingsSwitch().labelsHidden()
                .disabled(!hasSpace)
                .help(hasSpace ? "" : "Set this Profile on a Space first.")
        }
    }

    /// What Chromium holds for the profile now, else what its Preferences file saved (a profile no
    /// page has loaded in since launch).
    private func languages(profileID: UUID?) -> [String] {
        let path = store.profilePath(profile: profileID)
        if let json = PestoEngineRuntime.preference(BrowserLanguages.pref, forProfile: path) {
            return BrowserLanguages.codes(json)
        }
        let folder = path.map { URL(fileURLWithPath: $0) } ?? AppPaths.chromiumCache.appendingPathComponent("Default")
        return (try? Data(contentsOf: folder.appendingPathComponent("Preferences")))
            .flatMap(BrowserLanguages.codes(preferencesFile:)) ?? []
    }

    private func rename(_ id: UUID?) {
        guard let window = AppDialog.parentWindow else { return }
        let dialog = AppDialog(title: "Rename your Profile",
                               message: "This won’t affect the names of any of the Spaces associated with this Profile.",
                               actions: [DialogAction("Save"), .cancel], input: store.profileName(id), placeholder: "Profile name", requiresInput: true)
        dialog.present(over: window) { response in
            guard response == .alertFirstButtonReturn, let name = dialog.input else { return }
            store.renameProfile(id, to: name)
        }
    }

    private func delete(_ profile: BrowserProfile) {
        guard let window = AppDialog.parentWindow else { return }
        let dialog = AppDialog(title: "Delete “\(profile.name)”?",
                               message: "Deleting this Profile will permanently remove any cookies, history, preferences, and logins that belong to it.",
                               actions: [DialogAction("Delete Profile", role: .destructive), .cancel])
        dialog.present(over: window) { response in
            if response == .alertFirstButtonReturn { store.deleteProfile(profile.id) }
        }
    }
}
