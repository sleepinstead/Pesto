import SwiftUI

/// Create Profile: its name.
struct CreateProfileDialog: View {
    /// Settings ▸ Sync is on: the line under the name says what reaches the other Macs (bug-1453).
    var syncOn = false
    let onCreate: (String) -> Void
    let onCancel: () -> Void
    @State private var name = ""

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }
    private func create() { if !trimmed.isEmpty { onCreate(trimmed) } }

    var body: some View {
        DialogForm(title: "Create Profile", message: "Its own tabs, logins and history.", picture: .symbol("person"),
                   action: "Create Profile", enabled: !trimmed.isEmpty, onAction: create, onCancel: onCancel) {
            DialogTextField(text: $name, label: "Name", onSubmit: create)
            let note = ProfileSyncNote.runs(syncOn: syncOn)
            DialogNote(note.lead + note.bold + note.tail)
        }
        .onAppear {
            // For a test: the line under the name as it shows (bug-1453).
            let note = ProfileSyncNote.runs(syncOn: syncOn)
            HashLog.note("new profile dialog: \(note.lead)*\(note.bold)*\(note.tail)")
        }
    }
}

/// Add Website… and a tile's Edit… on the home page: the site's name and address.
struct HomeSiteDialog: View {
    let title: String
    let message: String
    let action: String
    let onSave: (_ url: String, _ name: String) -> Void
    let onCancel: () -> Void
    @State private var name: String
    @State private var url: String

    init(title: String, message: String, action: String, name: String, url: String,
         onSave: @escaping (_ url: String, _ name: String) -> Void, onCancel: @escaping () -> Void) {
        self.title = title
        self.message = message
        self.action = action
        self.onSave = onSave
        self.onCancel = onCancel
        _name = State(initialValue: name)
        _url = State(initialValue: url)
    }

    private var isSite: Bool { HomePage.site(typed: url, name: name) != nil }
    private func save() { if isSite { onSave(url, name) } }

    var body: some View {
        DialogForm(title: title, message: message, picture: .glyph(.globe), action: action, enabled: isSite, onAction: save, onCancel: onCancel) {
            DialogTextField(text: $url, label: "Website", placeholder: "example.com", onSubmit: save)
            DialogTextField(text: $name, label: "Name", placeholder: "Optional", opensFocused: false, onSubmit: save)
        }
    }
}

/// Edit Pinned URL… on a pinned tab or favorite (bug-54). Save takes only an address (TypedURL.pinnedDestination), so a search
/// or a script can't become the pinned page.
struct EditPinnedURLDialog: View {
    let onSave: (String) -> Void
    let onCancel: () -> Void
    @State private var text: String

    init(url: String, onSave: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        self.onSave = onSave
        self.onCancel = onCancel
        _text = State(initialValue: url)
    }

    private var destination: String? { TypedURL.pinnedDestination(text) }
    private func save() { if let destination { onSave(destination) } }

    var body: some View {
        DialogForm(title: "Edit Pinned URL", message: "The page this tab opens and goes back to.",
                   picture: .glyph(.pin), action: "Save", enabled: destination != nil, onAction: save, onCancel: onCancel) {
            let wrong = destination == nil && !text.trimmingCharacters(in: .whitespaces).isEmpty
            DialogTextField(text: $text, label: "Address", isError: wrong, onSubmit: save)
            if wrong { DialogNote("Type a full address, like example.com/page.", isError: true) }
        }
    }
}
