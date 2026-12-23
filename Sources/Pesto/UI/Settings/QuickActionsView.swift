import SwiftUI

struct QuickActionsView: View {
    @Environment(SidebarStore.self) private var store
    let close: () -> Void
    @State private var editing: String?
    @State private var alias = ""
    @State private var url = ""
    @State private var error: String?
    @FocusState private var aliasFocused: Bool

    var body: some View {
        SettingsSheetFrame("Quick Actions", about: "Type an alias in the command bar and press Return to open its URL.", close: close) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    SettingsField(placeholder: "Alias", text: $alias, isError: error != nil, onSubmit: save).frame(width: 110).focused($aliasFocused)
                    SettingsField(placeholder: "https://example.com/team", text: $url, isError: error != nil, onSubmit: save).accessibilityLabel("URL")
                    if editing != nil { Button("Cancel") { edit(nil) } }
                    Button(editing == nil ? "Add" : "Save", action: save)
                        .buttonStyle(PestoButtonStyle(kind: .hue(.blue), size: .small))
                        .disabled(alias.isEmpty || url.isEmpty)
                }
                .padding(.horizontal, 20)
                if let error { SettingsMessage(text: error, isError: true).padding(.horizontal, 20).padding(.top, 8) }
                SettingsSheetList(isEmpty: names.isEmpty, empty: "Add an alias and a URL above. Quick Actions stay on this Mac.") {
                    ForEach(names, id: \.self) { name in
                        if name != names.first { SettingsCardDivider() }
                        SettingsCardRow {
                            SettingsWords(title: name, detail: store.quickActions.destinations[name] ?? "", cuts: true)
                        } trailing: {
                            HStack(spacing: 0) {
                                SettingsIconButton("pencil", "Edit \(name)") { edit(name) }
                                SettingsIconButton("minus.circle", "Remove \(name)") {
                                    store.removeQuickAction(name)
                                    if editing == name { edit(nil) }
                                }
                            }
                        }
                    }
                }
                .padding(.top, 14)
            }
        }
        .onAppear { aliasFocused = true }
    }

    private var names: [String] { store.quickActions.destinations.keys.sorted() }

    private func save() {
        guard !alias.isEmpty, !url.isEmpty else { return }
        error = store.saveQuickAction(alias: alias, url: url, replacing: editing)
        if error == nil { edit(nil) }
    }

    private func edit(_ name: String?) {
        editing = name
        alias = name ?? ""
        url = name.flatMap { store.quickActions.destinations[$0] } ?? ""
        error = nil
        aliasFocused = true
    }
}
