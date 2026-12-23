import AppKit
import SwiftUI

/// Catalog entries stay visible when switched off. A custom subscription stays until removed.
struct BlockListRows: View {
    @Environment(SidebarStore.self) private var store
    private let lists = BlockLists.shared
    @State private var adding = false
    @State private var editingRules = false
    @State private var draft = ""
    @State private var text = ""
    @State private var error: String?

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: 0) {
            SettingsHeader("Built-in lists")
            SettingsCard {
                SettingsToggleRow("AdAway", detail: "Ad and tracker domains, in-app ads included.", icon: SettingsIcon("hand.raised.fill", .red), isOn: $store.settings.adAwayEnabled) {
                    RuleCountLine(count: lists.builtInCounts["adaway"])
                }
                SettingsCardDivider()
                SettingsToggleRow("Anudeep’s Blacklist", detail: "Known advertising and tracking servers.", icon: SettingsIcon("server.rack", .red), isOn: $store.settings.anudeepEnabled) {
                    RuleCountLine(count: lists.builtInCounts["anudeep"])
                }
            }
            SettingsHeader("Filter lists").padding(.top, SettingsMetrics.sectionGap)
            ForEach(DesktopFilterList.groups(selected: Set(store.settings.customBlocklists))) { group in
                FilterListGroupCard(title: group.category.title, selected: group.selectedCount, total: group.entries.count,
                                    icon: SettingsIcon(group.category.symbol, .orange),
                                    isExpanded: [.ads, .tracking, .security].contains(group.category)) {
                    ForEach(group.entries) { list in
                        SettingsCardDivider()
                        listRow(list.address, name: list.name, detail: list.detail).padding(.leading, SettingsMetrics.nameInset - SettingsMetrics.cardRowInset)
                    }
                }.padding(.bottom, 6)
            }
            SettingsFootnote("Lists block third-party domains on the pages you visit. They update by themselves, and filtering stays on this Mac.") {
                Button("Update Now") { store.settings.customBlocklists.forEach { lists.fetch($0) } }
                    .disabled(store.settings.customBlocklists.isEmpty || !lists.fetching.isEmpty)
                Button("Add List…") { error = nil; text = ""; adding = true }.disabled(adding)
            }
            if !store.settings.customFilterAddresses.isEmpty || adding {
                SettingsHeader("Your lists").padding(.top, SettingsMetrics.sectionGap)
                SettingsCard {
                    ForEach(store.settings.customFilterAddresses, id: \.self) { address in
                        listRow(address, name: lists.cached[address]?.name ?? address, detail: address, removable: true)
                        if address != store.settings.customFilterAddresses.last || adding { SettingsCardDivider() }
                    }
                    if adding { addListRow }
                }
            }
            ForEach([lists.networkFailure, error].compactMap { $0 }, id: \.self) { problem in
                SettingsMessage(text: problem, isError: true).padding(.horizontal, 2).padding(.top, 8)
            }
            SettingsHeader("Custom filters").padding(.top, SettingsMetrics.sectionGap)
            SettingsCard {
                SettingsToggleRow("Use my filters", detail: "Apply your saved rules.", icon: SettingsIcon("checkmark", .purple), isOn: $store.settings.personalFiltersEnabled)
                SettingsCardDivider()
                SettingsPlainRow("My filters", detail: "One domain, network rule, exception or element filter per line.", icon: SettingsIcon("pencil", .purple), trailing: {
                    Button("Edit…") { draft = store.settings.personalBlockFilters ?? ""; editingRules = true }
                        .disabled(editingRules)
                }) {
                    RuleCountLine(count: lists.personalCount(store.settings.personalBlockFilters))
                    if editingRules {
                        VStack(alignment: .leading, spacing: 8) {
                            TextEditor(text: $draft)
                                .font(.system(size: 12, design: .monospaced)).scrollContentBackground(.hidden)
                                .padding(6).frame(height: 120)
                                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color(nsColor: SettingsPalette.fieldEdge), lineWidth: 1).allowsHitTesting(false))
                                .accessibilityLabel("Custom filters")
                            SettingsMessage(text: "To allow network requests on a site, enter @@||example.org^$document.")
                            HStack(spacing: 8) {
                                Button("Cancel") { editingRules = false }
                                Button("Save Changes") {
                                    store.settings.personalBlockFilters = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : draft
                                    editingRules = false
                                }
                                .buttonStyle(PestoButtonStyle(kind: .hue(.blue), size: .small))
                                .disabled(draft == (store.settings.personalBlockFilters ?? ""))
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
        }
    }

    private func listRow(_ address: String, name: String, detail: String, removable: Bool = false) -> some View {
        SettingsPlainRow(name, detail: name == detail ? "" : detail, trailing: {
            if lists.fetching.contains(address) { ProgressView().controlSize(.mini) }
            if removable {
                SettingsIconButton("minus.circle", "Remove " + name) { store.settings.forgetFilterList(address) }
            }
            Toggle(name, isOn: Binding(
                get: { store.settings.customBlocklists.contains(address) },
                set: { store.settings.setFilterList(address, enabled: $0) }
            ))
            .settingsSwitch().labelsHidden()
            .accessibilityLabel(Text(verbatim: name == detail ? name : name + ", " + detail))
            .help(address)
        }) {
            if let failure = lists.failures[address] { SettingsMessage(text: failure, isError: true) }
            if store.settings.customBlocklists.contains(address) { RuleCountLine(count: lists.count(address)) }
        }
    }

    private var addListRow: some View {
        SettingsCardRow {
            SettingsField(placeholder: "https://example.com/list.txt", text: $text, onSubmit: addTyped)
        } trailing: {
            Button("Choose File…", action: chooseFile)
            Button("Cancel") { adding = false; error = nil }
            Button("Add", action: addTyped).buttonStyle(PestoButtonStyle(kind: .hue(.blue), size: .small))
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func addTyped() {
        apply(CustomBlocklist.adding(text, to: store.settings.customBlocklists, httpsOnly: false))
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose a block list: a hosts file, a list of domains or an Adblock Plus list."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        apply(CustomBlocklist.adding(url, to: store.settings.customBlocklists))
    }

    private func apply(_ addition: CustomBlocklist.Addition) {
        switch addition {
        case .invalid:
            error = "Enter the list’s web address, like https://example.com/list.txt."
            return
        case .added(let next):
            if let address = next.last { store.settings.setFilterList(address, enabled: true) }
        case .alreadyAdded:
            break
        }
        error = nil
        adding = false
    }

}

/// A block list's rules under its row: "48,210 rules · 3,102 Pesto can’t use" (BlockListCount).
private struct RuleCountLine: View {
    let count: BlockListCount?

    var body: some View {
        if let summary = count?.summary, !summary.isEmpty {
            Text(summary).textLine(12, 16).foregroundStyle(Color.settingsFaint).monospacedDigit()
                .accessibilityIdentifier("ruleCount")
        }
    }
}
