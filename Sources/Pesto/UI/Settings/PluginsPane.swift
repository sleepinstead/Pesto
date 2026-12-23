import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct PluginsPane: View {
    @State private var registry = LiveFolderPluginStore.shared
    @State private var error: String?
    @State private var preparing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsHeader("Live folder plugins")
            SettingsCard {
                if registry.packages.isEmpty {
                    SettingsCardRow {
                        SettingsMessage(text: "No plugins installed.")
                    } trailing: { EmptyView() }
                }
                ForEach(Array(registry.packages.sorted { $0.manifest.name < $1.manifest.name }.enumerated()), id: \.element.manifest.id) { index, package in
                    if index > 0 { SettingsCardDivider() }
                    SettingsCardRow {
                        SettingsRowName("\(package.manifest.name) \(package.manifest.version)",
                                        detail: registry.isBundled(package) ? "Built-in" : "Installed plugin", icon: SettingsIcon("folder.fill", .gray))
                    } trailing: {
                        HStack(spacing: 8) {
                            if !registry.isBundled(package) { Button("Remove…") { remove(package) } }
                            Toggle("Enable \(package.manifest.name)", isOn: Binding(
                                get: { registry.isEnabled(package.manifest.id) },
                                set: { enabled in Task { await registry.setEnabled(enabled, id: package.manifest.id) } }
                            )).labelsHidden().settingsSwitch()
                        }
                    }
                }
            }
            SettingsFootnote("Create folders from the sidebar’s Live Folders menu. Disabling or removing a plugin keeps its folders and tabs.") {
                if registry.reloading { ProgressView().controlSize(.small) }
                Button("Reload") {
                    Task {
                        await registry.reload()
                        await LiveFolderManager.shared.migrateFolders()
                        LiveFolderManager.shared.refreshStale()
                    }
                }
                .help("Read the plugins again")
                Button("Add Plugin…") { add() }
            }
            ForEach(Array(([error].compactMap { $0 } + registry.failures).enumerated()), id: \.offset) { _, message in
                SettingsMessage(text: message, isError: true).padding(.horizontal, 2).padding(.top, 8)
            }
        }
        .disabled(registry.reloading || preparing)
    }

    private func add() {
        guard let window = AppDialog.parentWindow else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.zip]
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose Plugin"
        panel.message = "Choose a ZIP archive containing a live folder plugin."
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            preparing = true
            Task {
                defer { preparing = false }
                do {
                    let archive = try await Task.detached { try LiveFolderPluginArchive(url: url) }.value
                    let package = archive.package
                    var permissions = package.manifest.sessionOrigins.map { "• " + $0 }
                    if package.manifest.sessionSetting != nil { permissions.append("• The address you enter when you add its folder") }
                    // A plugin reads these sites signed in as you, and can pass what it read from one to
                    // another in an address: say so, since that is what the user is trusting it with.
                    let message = permissions.isEmpty
                        ? "This plugin doesn’t use your browser session. It can’t read files or reach the network."
                        : "This plugin can load pages from these sites signed in as you, with the profile of the Space its folder is in, "
                            + "and can send what it reads to any of them:\n\n" + permissions.joined(separator: "\n")
                            + "\n\nOnly add plugins from people you trust."
                    AppDialog(title: "Add “\(package.manifest.name)”?", message: message,
                        actions: [DialogAction("Add Plugin", role: .adding), .cancel], icon: .tile("puzzlepiece.extension", .green)).present(over: window) { result in
                        guard result == .alertFirstButtonReturn else { return }
                        Task {
                            do { try await registry.install(archive.package.directory); error = nil }
                            catch { self.error = error.localizedDescription }
                        }
                    }
                } catch { self.error = error.localizedDescription }
            }
        }
    }

    private func remove(_ package: LiveFolderPluginPackage) {
        guard let window = AppDialog.parentWindow else { return }
        AppDialog(title: "Remove “\(package.manifest.name)”?",
            message: "The plugin will move to the Trash. Its existing folders and tabs will stay in the sidebar.",
            actions: [DialogAction("Remove Plugin", role: .destructive), .cancel], icon: .tile("puzzlepiece.extension", .red)).present(over: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            Task {
                do { try await registry.remove(package); error = nil }
                catch { self.error = error.localizedDescription }
            }
        }
    }
}
