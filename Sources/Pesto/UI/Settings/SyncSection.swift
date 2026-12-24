import AppKit
import SwiftUI

/// Advanced ▸ Data and Sync: a folder that a provider syncs (Dropbox, OneDrive, iCloud Drive) keeps the sidebar, the
/// settings and the shortcuts the same on the user's Macs (SettingsSyncService). Syncing through Apple's
/// iCloud containers needs a build Apple signed for them, so Pesto has only the folder. The same bundle backs Export…
/// and Import… for people with one Mac.
struct SyncSection: View {
    @Environment(SettingsSyncService.self) private var sync
    @State private var notice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .onChange(of: sync.pendingChoice != nil, initial: true) { _, asks in if asks { askWhichSidebar() } }
    }

    /// The folder already holds another Mac's sidebar: one of the two goes.
    private func askWhichSidebar() {
        guard let found = sync.pendingChoice, let window = AppDialog.parentWindow else { return }
        AppDialog(title: "Use the sidebar from your other Mac?",
                  message: Self.describe(found) + " Using it replaces this Mac’s sidebar, settings and shortcuts.",
                  actions: [DialogAction("Use That Sidebar"), DialogAction("Replace It with This Mac’s"), .cancel], icon: .tile("icloud", .main)).present(over: window) { response in
            switch response {
            case .alertFirstButtonReturn: sync.useRemote()
            case .alertSecondButtonReturn: sync.useLocal()
            default: sync.disable()
            }
        }
    }

    private func confirmImport(of url: URL, _ summary: SyncBundleSummary) {
        guard let window = AppDialog.parentWindow else { return }
        AppDialog(title: "Import these settings?",
                  message: Self.describe(summary) + " Importing replaces this Mac’s sidebar, settings and shortcuts.",
                  actions: [DialogAction("Import"), .cancel], icon: .tile("arrow.down.to.line", .main)).present(over: window) { response in
            if response == .alertFirstButtonReturn { sync.importBundle(from: url) { notice = $0 ?? "Settings imported." } }
        }
    }

    @ViewBuilder private var content: some View {
        SettingsHeader("Sync")
        SettingsCard {
            if case .folder(let path)? = sync.location {
                SettingsCardRow {
                    SettingsRowName(SettingsPage.syncSwitch, detail: (path as NSString).abbreviatingWithTildeInPath, icon: SettingsIcon("folder.fill", .indigo))
                } trailing: {
                    Button("Stop Syncing") { sync.disable() }
                }
            } else if sync.location == nil {
                SettingsCardRow {
                    SettingsRowName(SettingsPage.syncSwitch, detail: "Keep your Macs the same through iCloud Drive, Dropbox or OneDrive.",
                                    icon: SettingsIcon("folder.fill", .indigo))
                } trailing: {
                    Button("Choose…") { chooseFolder() }
                }
            }
            if sync.location != nil {
                SettingsCardDivider()
                SettingsCardRow {
                    SettingsIcon("arrow.triangle.2.circlepath", .indigo)
                    Text(status).textLine(13, 18).foregroundStyle(sync.error == nil ? Color.settingsFaint : Color.settingsError)
                } trailing: {
                    if !sync.otherDevices.isEmpty {
                        Text("Also on " + sync.otherDevices.joined(separator: ", ")).textLine(13, 18).foregroundStyle(Color.settingsFaint)
                    }
                }
            }
            SettingsCardDivider()
            SettingsCardRow {
                SettingsRowName("Settings file", icon: SettingsIcon("doc.fill", .indigo))
            } trailing: {
                Button("Export…") { exportBundle() }
                    .disabled(sync.transferring)
                Button("Import…") { importBundle() }
                    .disabled(sync.transferring)
            }
        }
        SettingsFootnote(notice ?? "Spaces, tabs, settings and shortcuts sync. Logins and history stay on each Mac.")
    }

    private var status: String {
        if let error = sync.error { return error }
        if sync.awaitingDownload { return "Waiting for iCloud to download your other Mac’s sidebar…" }
        if sync.pendingChoice != nil { return "Waiting for your choice" }
        guard let date = sync.lastSync else { return "Not synced yet" }
        return "Synced " + Self.relative.localizedString(for: date, relativeTo: Date())
    }

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return f
    }()

    private static func describe(_ s: SyncBundleSummary) -> String {
        let when = s.writtenAt.formatted(date: .abbreviated, time: .shortened)
        return "\(s.device) saved \(s.spaces) \(s.spaces == 1 ? "space" : "spaces") and \(s.tabs) \(s.tabs == 1 ? "tab" : "tabs") on \(when)."
    }

    private func folderPanel(prompt: String, message: String) -> NSOpenPanel {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = prompt
        panel.message = message
        return panel
    }

    private func chooseFolder() {
        let panel = folderPanel(prompt: "Sync Here", message: "Choose a folder your Macs share, in Dropbox, OneDrive or a similar service. Pesto keeps its files in a “Pesto” folder inside it.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        notice = nil
        if case .failed(let reason) = sync.enable(folder: url) { notice = reason }
    }

    private func exportBundle() {
        let panel = folderPanel(prompt: "Export", message: "Choose where to save a “Pesto” folder with your sidebar, settings and shortcuts.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        sync.export(to: url) { notice = $0.map { "Not exported: \($0)" } ?? "Exported to \((url.path as NSString).abbreviatingWithTildeInPath)/Pesto." }
    }

    private func importBundle() {
        let panel = folderPanel(prompt: "Import", message: "Choose the folder that holds the exported “Pesto” folder, or that folder itself.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        sync.summary(ofBundleIn: url) { summary in
            if let summary { confirmImport(of: url, summary) } else { notice = "The folder holds no Pesto settings." }
        }
    }
}
