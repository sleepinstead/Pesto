import AppKit
import SwiftUI

/// Advanced ▸ Data and Sync: your data in and out, and sync through a folder.
struct DataPane: View {
    let actions: SettingsActions
    @Environment(SidebarStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SyncSection()
            SettingsHeader("Your data").padding(.top, SettingsMetrics.sectionGap)
            SettingsCard {
                SettingsPlainRow("Import from another browser", detail: importDetail, icon: SettingsIcon("square.and.arrow.down.fill", .blue),
                                 trailing: { Button("Import…") { actions.importData() } })
                SettingsCardDivider()
                SettingsPlainRow("Export spaces and pinned tabs", detail: "Favorites and pinned tabs as a bookmarks file.", icon: SettingsIcon("bookmark.fill", .blue),
                                 trailing: { Button("Export…") { SidebarExport.run(store, in: NSApp.keyWindow) } })
                SettingsCardDivider()
                // Arc 1.176's Export Data (bug-1200).
                SettingsPlainRow("Export spaces and tabs as text", detail: "Every space and its tabs as Markdown.", icon: SettingsIcon("doc.text.fill", .blue),
                                 trailing: { Button("Export…") { SidebarExport.runDataExport(store, in: NSApp.keyWindow) } })
            }
        }
    }

    private var importDetail: String {
        let names = ImportSource.allCases.filter { !$0.kind.takesExportedFile && $0.isAvailable }.map(\.name)
        return names.isEmpty
            ? "Bring bookmarks, tabs and passwords from Safari."
            : "Bring tabs and passwords from \(names.prefix(2).joined(separator: ", ")) and more."
    }
}
