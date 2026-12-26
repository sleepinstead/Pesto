import SwiftUI

/// A profile to choose in a dialog: nil is the default one.
struct ProfileChoice: Hashable {
    let id: UUID?
    let name: String
}

/// New space: its name, its colour or icon, picked in one row, and its profile.
struct CreateSpaceDialog: View {
    typealias ShowIcons = (_ under: NSView, _ current: SpaceIcon, _ onPick: @escaping (SpaceIcon) -> Void, _ onClose: @escaping () -> Void) -> Void
    /// None where a space has no profile of its own (a standalone or incognito window).
    let profiles: [ProfileChoice]
    let showIcons: ShowIcons
    let onCreate: (SpaceDraft) -> Void
    let onCancel: () -> Void
    @State private var draft: SpaceDraft
    @State private var picksIcon = false
    private let palette = DialogPalette.app

    init(draft: SpaceDraft, profiles: [ProfileChoice] = [], showIcons: @escaping ShowIcons, onCreate: @escaping (SpaceDraft) -> Void, onCancel: @escaping () -> Void) {
        _draft = State(initialValue: draft)
        self.profiles = profiles
        self.showIcons = showIcons
        self.onCreate = onCreate
        self.onCancel = onCancel
    }

    private func create() { if draft.canCreate { onCreate(draft) } }

    var body: some View {
        DialogCard {
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("New space").textLine(13, 18, weight: .medium).foregroundStyle(Color(palette.body)).accessibilityAddTraits(.isHeader)
                    DialogInputField(text: $draft.name, placeholder: "Space name", name: "Space name", leading: 0, font: .systemFont(ofSize: 22, weight: .title),
                                     ink: NSColor(palette.title), placeholderInk: NSColor(palette.placeholder), onSubmit: create)
                        .frame(height: 30)
                }
                tile
            }
            .padding(EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 10))
            .dialogPart(0)
            Group {
                if picksIcon { SpaceIconRow(icon: $draft.icon, showIcons: showIcons).transition(Self.swap) }
                else { SpaceColorRow(color: $draft.color).transition(Self.swap) }
            }
            .animation(DialogMotion.part(0).moving, value: picksIcon)
            .dialogPart(1)
            if profiles.count > 1 { ProfileMenuRow(profiles: profiles, chosen: $draft.profileID).dialogPart(1) }
            DialogAnswers(action: "Create Space", enabled: draft.canCreate, onAction: create, onCancel: onCancel)
        }
    }

    private static let swap = AnyTransition.asymmetric(insertion: .offset(y: DialogMotion.partDrop).combined(with: .opacity), removal: .identity)

    /// The space's own tile. A press swaps the colours for the icons, and back.
    private var tile: some View {
        Button { picksIcon.toggle() } label: {
            DialogTile(fill: Color(hex: draft.color.hex)) {
                SpaceIconGlyph(icon: draft.icon, size: 20).foregroundStyle(.white).id(draft.icon)
                    .transition(.scale(scale: DialogMotion.pictureScale).combined(with: .opacity))
            }
            .animation(DialogMotion.pop.moving, value: draft.icon)
            .animation(.easeOut(duration: 0.25), value: draft.color)
            .overlay(alignment: .bottomTrailing) { DialogBadge(glyph: .pencil).offset(x: 7, y: 7) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(picksIcon ? "Choose a color" : "Choose an icon")
        .accessibilityLabel(picksIcon ? "Choose a color" : "Choose an icon")
        .clickTarget("Choose an icon")
    }
}

private struct SpaceIconGlyph: View {
    let icon: SpaceIcon
    let size: CGFloat

    var body: some View {
        switch icon {
        case .emoji(let e): Text(e).font(.system(size: size * 1.2))
        case .symbol(let name): PestoSymbol(name: name, size: size, weight: .regular)
        case .image(let data): Image(nsImage: NSImage(data: data) ?? NSImage()).resizable().scaledToFit().frame(width: size * 1.35, height: size * 1.35)
        case .none: Circle().frame(width: size * 0.4, height: size * 0.4)
        }
    }
}

extension ButtonSize {
    /// One of a row of colours or icons.
    static let choice = ButtonSize(height: 34, padding: 0, font: 13.5, icon: 18, gap: 0, corner: 10)
}

/// The eight colours in a row, the chosen one round and ticked.
private struct SpaceColorRow: View {
    @Binding var color: SpaceColor

    private static func fill(_ color: SpaceColor) -> ButtonColors.Fill? { HexColor.components(color.hex).map { ButtonColors.Fill(RGB($0.r, $0.g, $0.b)) } }

    var body: some View {
        HStack(spacing: DialogMetrics.rowGap) {
            ForEach(SpaceColor.allCases, id: \.self) { c in
                Button { color = c } label: {
                    GlyphView(glyph: .tick, size: 17, line: 2.6).foregroundStyle(.white).opacity(c == color ? 1 : 0).animation(.easeOut(duration: 0.15), value: color)
                }
                .buttonStyle(PestoButtonStyle(size: .choice, fills: true, rest: Self.fill(c), keepsRest: true, isRound: c == color))
                .help(c.name)
                .accessibilityLabel(c.name)
                .accessibilityAddTraits(c == color ? [.isSelected] : [])
            }
        }
    }
}

/// A few icons, and at the end the picker with all of them.
private struct SpaceIconRow: View {
    @Binding var icon: SpaceIcon
    let showIcons: CreateSpaceDialog.ShowIcons
    @State private var anchor = DialogAnchor()
    @State private var isOpen = false
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        let own = SpaceDraft.symbols.contains { icon == .symbol($0) }
        HStack(spacing: DialogMetrics.rowGap) {
            ForEach(SpaceDraft.symbols, id: \.self) { name in
                cell(chosen: icon == .symbol(name), .symbol(name)) { icon = .symbol(name) }.accessibilityLabel(name)
            }
            cell(chosen: !own, own ? .symbol("ellipsis") : icon) {
                guard !isOpen, let view = anchor.view else { return }
                isOpen = true
                showIcons(view, icon, { icon = $0 }, { isOpen = false })
            }
            .background(DialogAnchorView(anchor: anchor))
            .help("More icons")
            .accessibilityLabel("More icons")
        }
    }

    private func cell(chosen: Bool, _ shown: SpaceIcon, press: @escaping () -> Void) -> some View {
        Button(action: press) { SpaceIconGlyph(icon: shown, size: 14).foregroundStyle(Color(chosen ? palette.mainInk : palette.title)) }
            .buttonStyle(PestoButtonStyle(kind: chosen ? .main : .grey, size: .choice, fills: true, isRound: chosen))
            .accessibilityAddTraits(chosen ? [.isSelected] : [])
    }
}

/// The view something opens under.
final class DialogAnchor { weak var view: NSView? }

struct DialogAnchorView: NSViewRepresentable {
    let anchor: DialogAnchor
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
}

/// "Profile", and the chosen one at the right: Pesto's own menu opens under it.
private struct ProfileMenuRow: View {
    let profiles: [ProfileChoice]
    @Binding var chosen: UUID?
    @State private var anchor = DialogAnchor()
    @State private var isOpen = false
    @Environment(\.dialogPalette) private var palette

    private var name: String { profiles.first { $0.id == chosen }?.name ?? profiles.first?.name ?? "" }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                Text("Profile").tracking(-0.08)
                Spacer(minLength: 10)
                LetterTile(letter: ToastMessage.initial(name), size: 11.5)
                Text(name).tracking(-0.08).lineLimit(1)
                GlyphView(glyph: .chevronDown, size: 16, line: 2).foregroundStyle(Color(palette.wellPlaceholder))
                    .rotationEffect(.degrees(isOpen ? 180 : 0)).animation(ButtonMotion.corner.moving, value: isOpen)
            }
            .font(.system(size: 13.5, weight: .medium))
        }
        .buttonStyle(PestoButtonStyle(kind: .quiet, size: .dialog, fills: true, rest: palette.well))
        .background(DialogAnchorView(anchor: anchor))
        .accessibilityLabel("Profile")
        .accessibilityValue(name)
        .clickTarget("Profile")
    }

    private func open() {
        guard let view = anchor.view else { return }
        let menu = NSMenu(), pick = MenuPick { chosen = profiles[$0].id }
        for (i, profile) in profiles.enumerated() {
            let item = NSMenuItem(title: profile.name, action: #selector(MenuPick.pick(_:)), keyEquivalent: "")
            item.target = pick
            item.tag = i
            item.state = profile.id == chosen ? .on : .off
            menu.addItem(item)
        }
        menu.minimumWidth = view.bounds.width
        isOpen = true
        // The arrow turns while the menu, which waits for its answer, is up.
        DispatchQueue.main.async {
            menu.toggle(from: view, at: NSPoint(x: 0, y: view.isFlipped ? view.bounds.maxY + 3 : -3))
            withExtendedLifetime(pick) { isOpen = false }
        }
    }

    private final class MenuPick: NSObject {
        private let picked: (Int) -> Void
        init(_ picked: @escaping (Int) -> Void) { self.picked = picked }
        @objc func pick(_ item: NSMenuItem) { picked(item.tag) }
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
        DialogForm(title: "Create Profile", message: "Each profile has its own logins and history.", picture: .symbol("person"),
                   action: "Create Profile", enabled: !trimmed.isEmpty, onAction: create, onCancel: onCancel) {
            DialogTextField(text: $name, label: "Name", onSubmit: create)
            let note = ProfileSyncNote.runs(syncOn: syncOn)
            DialogNote(note.lead + note.bold + note.tail)
            if let space { DialogTickRow(title: "Use it in “\(space.title)”", isOn: $moves) }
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
            DialogForm(title: "Change profile of “\(space.title)”", message: "Each profile has its own logins and history.", picture: .space(space.icon),
                       action: "Change", enabled: chosen != space.profileID, onAction: { onChange(chosen) }, onCancel: onCancel) {
                ForEach([ProfileChoice(id: nil, name: defaultName)] + profiles.map { ProfileChoice(id: $0.id, name: $0.name) }, id: \.self) { profile in
                    ProfileRow(profile: profile, ticked: chosen == profile.id) { chosen = profile.id }
                }
                DialogButton(title: "New Profile", size: .dialog, fills: true, leads: true) { creating = true }
            }
        }
    }
}

/// A profile to choose: its letter, its name and a tick.
private struct ProfileRow: View {
    let profile: ProfileChoice
    let ticked: Bool
    let press: () -> Void
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        Button(action: press) {
            HStack(spacing: 12) {
                LetterTile(letter: ToastMessage.initial(profile.name), side: 24)
                Text(profile.name).font(.system(size: 13.5, weight: .medium)).tracking(-0.08).frame(maxWidth: .infinity, alignment: .leading)
                GlyphView(glyph: .tick, size: 18, line: 2.3).scaleEffect(ticked ? 1 : 0.5).opacity(ticked ? 1 : 0).animation(DialogMotion.pop.moving, value: ticked)
            }
        }
        .buttonStyle(PestoButtonStyle(kind: .quiet, size: .dialog, fills: true, rest: palette.well))
        .accessibilityLabel(profile.name)
        .accessibilityAddTraits(ticked ? [.isSelected] : [])
        .clickTarget(profile.name)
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
