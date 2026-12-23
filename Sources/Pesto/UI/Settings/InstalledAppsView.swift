import SwiftUI

/// Settings ▸ Links ▸ Apps…: the sites installed as apps with File ▸ Install Page as App… (bug-470), each with
/// Open and Remove. Not in Arc. Removing one takes its window, its Dock icon and its launcher in Applications ▸ Web Apps.
struct InstalledAppsView: View {
    @Environment(SidebarStore.self) private var store
    let close: () -> Void
    private var installed: InstalledApps { InstalledApps.shared }

    var body: some View {
        SettingsSheetFrame("Apps", about: "Sites you installed as apps, each with its own window and Dock icon.", close: close) {
            VStack(spacing: 0) {
                SettingsSheetList(isEmpty: installed.apps.isEmpty, empty: "Use File ▸ Install Page as App… on any site to give it a window and Dock icon of its own.") {
                    ForEach(Array(installed.apps.enumerated()), id: \.offset) { i, app in
                        if i > 0 { SettingsCardDivider() }
                        SettingsCardRow {
                            SettingsWords(title: app.app.name, detail: URL(string: app.app.startURL)?.host ?? app.app.startURL, cuts: true)
                        } trailing: {
                            Button("Open") { installed.open(app) }
                            SettingsIconButton("minus.circle", "Remove \(app.app.name)") { installed.remove(app) }
                        }
                    }
                }
                SettingsSheetNote("Apps open on the profile you installed them from, so you stay signed in. Their launchers are in Applications ▸ Web Apps.")
            }
        }
        .onAppear { installed.reload(store: store) }
    }
}
