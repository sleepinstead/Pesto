import SwiftUI

/// Settings ▸ Profiles' search engines, under the Search engine row (CustomSearchEngine): a row for each engine added,
/// with its name, the keyword the command bar takes Tab on, a pencil that changes both and a remove button, then a field
/// that adds one from its address with %s. The list is the app's, so every profile's card shows the same one; the
/// shown profile's own keywords count as taken. Not in Arc, which added engines on Chromium's page only (Search
/// Settings…, still there for the rest); built from its card rows.
struct CustomSearchEngineRows: View {
    let store: SidebarStore
    /// The profile whose card this is (nil is Default).
    let profileID: UUID?
    @State private var address = ""
    /// The engine the pencil opened, with its fields.
    @State private var editing: UUID?
    @State private var name = ""
    @State private var keyword = ""
    /// Why the last add or change wasn't taken, under the row it came from.
    @State private var problem: String?

    var body: some View {
        ForEach(store.settings.customSearchEngines) { engine in
            SettingsCardDivider()
            if editing == engine.id { editRow(engine) } else { row(engine) }
        }
        SettingsCardDivider()
        addRow
    }

    private func row(_ engine: CustomSearchEngine) -> some View {
        SettingsCardRow {
            SettingsIcon("magnifyingglass", .gray)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(engine.name).textLine(13, 18, weight: .medium).lineLimit(1)
                Text(engine.keyword).textLine(12, 16).foregroundStyle(Color.settingsFaint).lineLimit(1).truncationMode(.middle)
            }
            .help(engine.address)
        } trailing: {
            HStack(spacing: 0) {
                SettingsIconButton("pencil", "Edit \(engine.name)") { startEditing(engine) }
                SettingsIconButton("minus.circle", "Remove \(engine.name)") { remove(engine) }
            }
        }
    }

    private func editRow(_ engine: CustomSearchEngine) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                SettingsField(placeholder: "Name", text: $name) { save(engine) }
                SettingsField(placeholder: "Keyword", text: $keyword) { save(engine) }.frame(width: 120)
            }
            problemLine
            HStack(spacing: 8) {
                Text(verbatim: engine.address).textLine(12, 16).foregroundStyle(Color.settingsFaint).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                Button("Cancel") { stopEditing() }
                Button("Save") { save(engine) }.buttonStyle(PestoButtonStyle(kind: .hue(.blue), size: .small))
            }
        }
        .padding(SettingsMetrics.cardRowInset)
    }

    private var addRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsWords(title: "Add a search engine", detail: "Its address, with %s where the search words go. Every profile gets it.")
            HStack(spacing: 8) {
                SettingsField(placeholder: "https://example.com/search?q=%s", text: $address, onSubmit: add)
                Button("Add", action: add).disabled(!CustomSearchEngine.canAdd(address))
            }
            if editing == nil {
                if problem == nil, let hint = CustomSearchEngine.addHint(for: address) {
                    SettingsMessage(text: hint)
                } else {
                    problemLine
                }
            }
        }
        .padding(SettingsMetrics.cardRowInset)
    }

    @ViewBuilder private var problemLine: some View {
        if let problem { SettingsMessage(text: problem, isError: true) }
    }

    private func add() {
        guard CustomSearchEngine.canAdd(address) else { return }
        stopEditing()
        switch SearchEngines.shared.addCustom(address, profileID: profileID, store: store) {
        case .success: address = ""
        case .failure(let reason): problem = reason.message
        }
    }

    private func startEditing(_ engine: CustomSearchEngine) {
        editing = engine.id
        name = engine.name
        keyword = engine.keyword
        problem = nil
    }

    private func stopEditing() {
        editing = nil
        problem = nil
    }

    private func save(_ engine: CustomSearchEngine) {
        if let reason = SearchEngines.shared.editCustom(engine.id, name: name, keyword: keyword, profileID: profileID, store: store) {
            problem = reason.message
        } else {
            stopEditing()
        }
    }

    private func remove(_ engine: CustomSearchEngine) {
        if editing == engine.id { stopEditing() }
        SearchEngines.shared.removeCustom(engine.id, store: store)
    }
}
