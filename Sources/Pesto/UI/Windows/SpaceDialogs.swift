import SwiftUI

/// Create Space: Dia's Create Profile dialog (2x screenshot, 22 Dec 2026) for a space: its name, one of eight colours, and
/// whether it uses the current space's sign-ins.
struct CreateSpaceDialog: View {
    let onCreate: (SpaceDraft) -> Void
    let onCancel: () -> Void
    @State private var draft: SpaceDraft

    init(draft: SpaceDraft, onCreate: @escaping (SpaceDraft) -> Void, onCancel: @escaping () -> Void) {
        _draft = State(initialValue: draft)
        self.onCreate = onCreate
        self.onCancel = onCancel
    }

    private func create() { if draft.canCreate { onCreate(draft) } }

    var body: some View {
        DialogForm(title: "Create Space", message: "Spaces keep the tabs, pins and folders for each part of your life apart.",
                   action: "Create Space", enabled: draft.canCreate, onAction: create, onCancel: onCancel) {
            DialogLabel("Name")
            DialogTextField(text: $draft.name, placeholder: "Space Name", onSubmit: create).padding(.top, 7)
            DialogLabel("Color").padding(.top, 25)
            DialogColorRow(color: $draft.color).padding(.top, 11)
            DialogSwitchRow(title: "Share data with current profile", isOn: $draft.sharesData).padding(.top, 20)
        }
    }
}

/// Create Profile: a name, and whether the space it was opened from moves onto it.
struct CreateProfileDialog: View {
    /// The space it was opened from; nil from Settings, where no space moves.
    let space: Space?
    /// Settings ▸ Sync is on: the line under the name says what reaches the other Macs (bug-1453).
    var syncOn = false
    let onCreate: (String, Set<UUID>) -> Void
    let onCancel: () -> Void
    @State private var name = ""
    @State private var moves = true

    init(space: Space?, syncOn: Bool = false, onCreate: @escaping (String, Set<UUID>) -> Void, onCancel: @escaping () -> Void) {
        self.space = space
        self.syncOn = syncOn
        self.onCreate = onCreate
        self.onCancel = onCancel
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }
    private func create() { if !trimmed.isEmpty { onCreate(trimmed, moves ? Set([space?.id].compactMap { $0 }) : []) } }

    var body: some View {
        DialogForm(title: "Create Profile", message: "Profiles separate your logins, cookies, passwords, extensions, credit cards and history.",
                   action: "Create Profile", enabled: !trimmed.isEmpty, onAction: create, onCancel: onCancel) {
            DialogLabel("Name")
            DialogTextField(text: $name, placeholder: "Profile Name", onSubmit: create).padding(.top, 7)
            let note = ProfileSyncNote.runs(syncOn: syncOn)
            DialogNote(note.lead + note.bold + note.tail).padding(.top, 8)
            if let space {
                DialogSwitchRow(title: "Use it in “\(space.title)”", isOn: $moves).padding(.top, 20)
            }
        }
        .onAppear {
            // For a test: the line under the name as it shows (bug-1453).
            let note = ProfileSyncNote.runs(syncOn: syncOn)
            PestoLog.note("new profile dialog: \(note.lead)*\(note.bold)*\(note.tail)")
        }
    }
}

/// Spaces ▸ Change Profile: the profiles as a list, the space's ticked; New Profile… goes on to Create Profile.
struct ChangeProfileDialog: View {
    let space: Space
    let profiles: [BrowserProfile]
    /// The Default profile's name (bug-666).
    var defaultName = ProfileNames.defaultName
    var syncOn = false
    let onChange: (UUID?) -> Void
    let onCreate: (String, Set<UUID>) -> Void
    let onCancel: () -> Void
    @State private var chosen: UUID?
    @State private var creating = false

    init(space: Space, profiles: [BrowserProfile], defaultName: String = ProfileNames.defaultName, syncOn: Bool = false,
         onChange: @escaping (UUID?) -> Void, onCreate: @escaping (String, Set<UUID>) -> Void, onCancel: @escaping () -> Void) {
        self.space = space
        self.profiles = profiles
        self.defaultName = defaultName
        self.syncOn = syncOn
        self.onChange = onChange
        self.onCreate = onCreate
        self.onCancel = onCancel
        _chosen = State(initialValue: space.profileID)
    }

    var body: some View {
        if creating {
            CreateProfileDialog(space: space, syncOn: syncOn, onCreate: onCreate, onCancel: onCancel)
        } else {
            DialogForm(title: "Change “\(space.title)” Profile",
                       message: "Each profile has its own logins and extensions, so you may have to sign in to websites again.",
                       action: "Change Profile", enabled: chosen != space.profileID, onAction: { onChange(chosen) }, onCancel: onCancel) {
                DialogChoiceList(rows: [.init(title: defaultName, ticked: chosen == nil) { chosen = nil }]
                    + profiles.map { p in .init(title: p.name, ticked: chosen == p.id) { chosen = p.id } }
                    + [.init(title: "New Profile…", ticked: false) { creating = true }])
            }
        }
    }
}

/// Rows to choose one of, in a dialog's grey box, the chosen one ticked.
struct DialogChoiceList: View {
    struct Row {
        let title: String
        let ticked: Bool
        let choose: () -> Void
    }
    let rows: [Row]
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DialogMetrics.control + 1, style: .continuous)
        VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { i in
                if i > 0 { Rectangle().fill(Color(palette.fieldEdge)).frame(height: 1).padding(.horizontal, 12) }
                Button(action: rows[i].choose) {
                    HStack {
                        Text(rows[i].title).font(.system(size: 13)).foregroundStyle(Color(palette.title))
                        Spacer()
                        if rows[i].ticked {
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(palette.title))
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 38)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(rows[i].ticked ? [.isSelected] : [])
            }
        }
        .background(shape.fill(Color(palette.fieldFill)))
        .overlay(shape.strokeBorder(Color(palette.fieldEdge), lineWidth: 1).allowsHitTesting(false))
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
        DialogForm(title: title, message: message, action: action, enabled: isSite, onAction: save, onCancel: onCancel) {
            DialogLabel("Website")
            DialogTextField(text: $url, placeholder: "example.com", onSubmit: save).padding(.top, 7)
            DialogLabel("Name").padding(.top, 18)
            DialogTextField(text: $name, placeholder: "Optional", opensFocused: false, onSubmit: save).padding(.top, 7)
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
        DialogForm(title: "Edit Pinned URL", message: "The page this tab opens first, and goes back to when you click its icon.",
                   action: "Save", enabled: destination != nil, onAction: save, onCancel: onCancel) {
            DialogTextField(text: $text, placeholder: "Enter a URL…", onSubmit: save)
        }
    }
}
