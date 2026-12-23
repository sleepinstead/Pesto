import SwiftUI

/// Create Space: its icon, picked on the space's own tile, its name and one of eight colours.
struct CreateSpaceDialog: View {
    typealias ShowIcons = (_ under: NSView, _ current: SpaceIcon, _ onPick: @escaping (SpaceIcon) -> Void, _ onClose: @escaping () -> Void) -> Void
    let showIcons: ShowIcons
    let onCreate: (SpaceDraft) -> Void
    let onCancel: () -> Void
    @State private var draft: SpaceDraft

    init(draft: SpaceDraft, showIcons: @escaping ShowIcons, onCreate: @escaping (SpaceDraft) -> Void, onCancel: @escaping () -> Void) {
        _draft = State(initialValue: draft)
        self.showIcons = showIcons
        self.onCreate = onCreate
        self.onCancel = onCancel
    }

    private func create() { if draft.canCreate { onCreate(draft) } }

    var body: some View {
        DialogForm(title: "Create Space", message: "Each space has its own tabs, pins and folders.",
                   action: "Create Space", enabled: draft.canCreate, onAction: create, onCancel: onCancel) {
            SpaceIconTile(icon: $draft.icon, color: draft.color, showIcons: showIcons)
        } content: {
            DialogLabeled("Name") { DialogTextField(text: $draft.name, placeholder: "Space Name", onSubmit: create) }
            DialogLabeled("Color") { DialogColorRow(color: $draft.color) }
        }
    }
}

/// The tile of a space being made, in its colour with its icon on it. A press opens the icon picker.
private struct SpaceIconTile: View {
    @Binding var icon: SpaceIcon
    let color: SpaceColor
    let showIcons: CreateSpaceDialog.ShowIcons
    @State private var anchor = Anchor()
    @State private var isOpen = false
    @Environment(\.dialogPalette) private var palette

    /// The view the picker hangs from.
    final class Anchor { weak var view: NSView? }

    private struct AnchorView: NSViewRepresentable {
        let anchor: Anchor
        func makeNSView(context: Context) -> NSView {
            let view = NSView()
            anchor.view = view
            return view
        }
        func updateNSView(_ view: NSView, context: Context) {}
    }

    var body: some View {
        Button {
            guard !isOpen, let view = anchor.view else { return }
            isOpen = true
            showIcons(view, icon, { icon = $0 }, { isOpen = false })
        } label: {
            let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
            glyph
                .foregroundStyle(.white)
                .frame(width: DialogMetrics.tile, height: DialogMetrics.tile)
                .background(shape.fill(Color(hex: color.hex)))
                .overlay { if isOpen { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color(palette.focusRing), lineWidth: 2).padding(-4) } }
                .overlay(alignment: .bottomTrailing) {
                    PestoSymbol(name: "pencil", size: 8, weight: .bold).foregroundStyle(Color(palette.title))
                        .frame(width: 14, height: 14)
                        .background(Circle().fill(Color(palette.button(.grey).hover.over(palette.card))))
                        .padding(2)
                        .background(Circle().fill(Color(palette.card)))
                        .offset(x: 5, y: 5)
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .background(AnchorView(anchor: anchor))
        .animation(.easeOut(duration: 0.12), value: color)
        .help("Choose an icon")
        .accessibilityLabel("Choose an icon")
        .clickTarget("Choose an icon")
    }

    @ViewBuilder private var glyph: some View {
        switch icon {
        case .emoji(let e): Text(e).font(.system(size: 22))
        case .symbol(let name): PestoSymbol(name: name, size: 18)
        case .image(let data): Image(nsImage: NSImage(data: data) ?? NSImage()).resizable().scaledToFit().frame(width: 26, height: 26)
        case .none: Circle().frame(width: 8, height: 8)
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
                   symbol: "person", action: "Create Profile", enabled: !trimmed.isEmpty, onAction: create, onCancel: onCancel) {
            DialogLabeled("Name") {
                DialogTextField(text: $name, placeholder: "Profile Name", onSubmit: create)
                let note = ProfileSyncNote.runs(syncOn: syncOn)
                DialogNote(note.lead + note.bold + note.tail)
            }
            if let space { DialogSwitchRow(title: "Use it in “\(space.title)”", isOn: $moves) }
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
                       symbol: "person.2", action: "Change Profile", enabled: chosen != space.profileID, onAction: { onChange(chosen) }, onCancel: onCancel) {
                DialogBox(rows: [row(defaultName, nil)] + profiles.map { row($0.name, $0.id) } + [
                    AnyView(Button { creating = true } label: {
                        HStack(spacing: 10) {
                            PestoSymbol(name: "plus", size: 11, weight: .semibold).frame(width: 14)
                            Text("New Profile…").textLine(13, 18, weight: .medium)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain))
                ])
            }
        }
    }

    private func row(_ name: String, _ id: UUID?) -> AnyView {
        AnyView(Button { chosen = id } label: { ProfileRow(name: name, dot: ProfileDot.color(id, among: profiles.map(\.id)), ticked: chosen == id) }
            .buttonStyle(.plain)
            .accessibilityAddTraits(chosen == id ? [.isSelected] : []))
    }
}

/// A profile to choose: its dot, its name and a tick.
private struct ProfileRow: View {
    let name: String
    let dot: RGB
    let ticked: Bool
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(Color(dot)).frame(width: 10, height: 10).padding(.horizontal, 2)
            Text(name).textLine(13, 18, weight: .medium)
            Spacer(minLength: 0)
            if ticked { PestoSymbol(name: "checkmark", size: 11, weight: .bold).foregroundStyle(Color(palette.link)) }
        }
        .contentShape(Rectangle())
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
        DialogForm(title: title, message: message, symbol: "globe", action: action, enabled: isSite, onAction: save, onCancel: onCancel) {
            VStack(alignment: .leading, spacing: 14) {
                DialogLabeled("Website") { DialogTextField(text: $url, placeholder: "example.com", onSubmit: save) }
                DialogLabeled("Name") { DialogTextField(text: $name, placeholder: "Optional", opensFocused: false, onSubmit: save) }
            }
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
                   symbol: "pin", action: "Save", enabled: destination != nil, onAction: save, onCancel: onCancel) {
            let wrong = destination == nil && !text.trimmingCharacters(in: .whitespaces).isEmpty
            VStack(alignment: .leading, spacing: 7) {
                DialogTextField(text: $text, placeholder: "Enter a URL…", isError: wrong, onSubmit: save)
                if wrong { DialogNote("Type a full address, like example.com/page.", isError: true) }
            }
        }
    }
}
