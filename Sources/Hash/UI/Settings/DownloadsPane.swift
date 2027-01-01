import AppKit
import SwiftUI

/// Settings ▸ Downloads: where each profile saves its files. One row while there is only Default, else one for each by name.
struct DownloadsPane: View {
    let nav: SettingsNavigation
    @Environment(SidebarStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.profiles.isEmpty {
                SettingsCard {
                    SettingsCardRow { SettingsRowName("Download location") } trailing: {
                        DownloadLocationPicker(store: store, profileID: nil)
                    }
                }
            } else {
                SettingsHeader("Download location")
                SettingsCard {
                    ForEach(Array(([nil] + store.profiles.map { Optional($0.id) }).enumerated()), id: \.element) { i, id in
                        if i > 0 { SettingsCardDivider() }
                        SettingsCardRow { SettingsRowName(store.profileName(id)) } trailing: {
                            DownloadLocationPicker(store: store, profileID: id)
                        }
                        .disabled(id != nil && store.profilePath(profile: id) == nil)
                    }
                }
            }
        }
        .id(nav.shown)  // read again each time Settings comes up: a folder may be gone
    }
}

/// A profile's folder, another one, or a question for each file.
struct DownloadLocationPicker: View {
    let store: SidebarStore
    let profileID: UUID?

    private enum DownloadChoice: Hashable { case folder, ask, other }

    var body: some View {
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
}
