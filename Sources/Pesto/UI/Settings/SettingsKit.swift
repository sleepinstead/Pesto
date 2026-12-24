import AppKit
import SwiftUI

// The boxes and rows of Settings' SwiftUI blocks (profiles, extensions, block lists, …), drawn as SettingsFormView draws
// the rest.

extension Color {
    static let settingsHairline = Color(nsColor: SettingsPalette.hairline)
    static let settingsTitle = Color(nsColor: SettingsPalette.title)
    static let settingsFaint = Color(nsColor: SettingsPalette.faint)
    static let settingsError = Color(nsColor: SettingsPalette.error)
}

/// The dialogs' colours for light and dark, and Settings' small buttons.
private struct SettingsLook: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.buttonStyle(PestoButtonStyle(size: .small)).foregroundStyle(Color.settingsTitle)
            .environment(\.dialogPalette, scheme == .light ? .light : .dark)
    }
}

extension View {
    func settingsLook() -> some View { modifier(SettingsLook()) }

    /// Pesto's switch, ink while it is on.
    func settingsSwitch() -> some View { toggleStyle(PestoSwitchStyle(showsLabel: false)) }

    func settingsCardLook() -> some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.cardCorner, style: .continuous)
        return frame(maxWidth: .infinity)
            .background(shape.fill(Color(nsColor: SettingsPalette.card)))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.settingsHairline, lineWidth: 1).allowsHitTesting(false))
    }
}

struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View { VStack(spacing: 0) { content }.settingsCardLook() }
}

/// One row of a box: its name on the left, its control on the right.
struct SettingsCardRow<Leading: View, Trailing: View>: View {
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: SettingsMetrics.rowGap) {
            leading
            Spacer(minLength: 0)
            HStack(spacing: 8) { trailing }
        }
        .padding(.horizontal, SettingsMetrics.cardRowInset)
        .padding(.vertical, 7)
        .frame(minHeight: SettingsMetrics.cardRowHeight)
    }
}

/// The coloured tile before a row's name, as SettingsTileView draws it.
struct SettingsIcon: View {
    let symbol: String
    let color: Color
    init(_ symbol: String, _ color: SettingsRow.Tile.Color) {
        self.symbol = symbol
        self.color = Color(nsColor: color.nsColor)
    }
    var body: some View {
        Image(systemName: symbol).font(.system(size: 11, weight: .medium)).foregroundStyle(.white)
            .frame(width: SettingsMetrics.tile, height: SettingsMetrics.tile)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(color))
            .accessibilityHidden(true)
    }
}

/// A row's name with the line under it.
struct SettingsWords: View {
    let title: String
    var detail = ""
    /// One line, its middle cut out: a path or an address.
    var cuts = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).textLine(13, 18, weight: .medium).lineLimit(1)
            if !detail.isEmpty {
                if cuts {
                    Text(detail).textLine(12, 16).foregroundStyle(Color.settingsFaint).lineLimit(1).truncationMode(.middle).help(detail)
                } else {
                    Text(detail).textLine(12, 16).foregroundStyle(Color.settingsFaint).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// A row's tile, its name and the line under it.
struct SettingsRowName: View {
    let title: String
    let detail: String
    let icon: SettingsIcon
    init(_ title: String, detail: String = "", icon: SettingsIcon) {
        self.title = title
        self.detail = detail
        self.icon = icon
    }
    var body: some View {
        icon
        SettingsWords(title: title, detail: detail, cuts: true)
    }
}

/// The hairline between a box's rows.
struct SettingsCardDivider: View {
    var body: some View { Rectangle().fill(Color.settingsHairline).frame(height: 1) }
}

/// The title over a box.
struct SettingsHeader: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).textLine(13, 18, weight: .title)
            .padding(.leading, 2)
            .padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

/// What stands under a box: a note, with the buttons that add to it at the right.
struct SettingsFootnote<Buttons: View>: View {
    let text: String
    @ViewBuilder let buttons: Buttons
    init(_ text: String, @ViewBuilder buttons: () -> Buttons = { EmptyView() }) {
        self.text = text
        self.buttons = buttons()
    }
    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(text).textLine(12, 16).foregroundStyle(Color.settingsFaint).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            buttons
        }
        .padding(.horizontal, 2)
        .padding(.top, 10)
    }
}

/// A line of small text in a pane: a problem in red, anything else faint.
struct SettingsMessage: View {
    let text: String
    var isError = false
    var body: some View {
        Text(text).textLine(12, 16).foregroundStyle(isError ? Color.settingsError : Color.settingsFaint).fixedSize(horizontal: false, vertical: true)
    }
}

/// A row with a line under its name. `below` holds what belongs to it: a count, a field.
struct SettingsPlainRow<Trailing: View, Below: View>: View {
    let title: String
    let detail: String
    let icon: SettingsIcon?
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let below: Below

    init(_ title: String, detail: String, icon: SettingsIcon? = nil, @ViewBuilder trailing: () -> Trailing,
         @ViewBuilder below: () -> Below = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self.icon = icon
        self.trailing = trailing()
        self.below = below()
    }

    var body: some View {
        SettingsCardRow {
            icon
            VStack(alignment: .leading, spacing: 0) {
                SettingsWords(title: title, detail: detail)
                below.font(.system(size: 12))
            }
        } trailing: { trailing }
    }
}

/// A plain row whose control is a switch.
struct SettingsToggleRow<Below: View>: View {
    let title: String
    let detail: String
    let icon: SettingsIcon?
    @Binding var isOn: Bool
    @ViewBuilder let below: Below

    init(_ title: String, detail: String = "", icon: SettingsIcon? = nil, isOn: Binding<Bool>, @ViewBuilder below: () -> Below = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self.icon = icon
        self._isOn = isOn
        self.below = below()
    }

    var body: some View {
        SettingsPlainRow(title, detail: detail, icon: icon, trailing: { Toggle(title, isOn: $isOn).settingsSwitch().labelsHidden() }, below: { below })
    }
}

/// A field in a row or a sheet: a box on the card, ringed while it has the keys.
struct SettingsField: View {
    let placeholder: String
    @Binding var text: String
    /// What it stands on: a row's box, or the card itself.
    var onCard = false
    var isError = false
    var onSubmit: () -> Void = {}
    @FocusState private var focused: Bool
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ButtonSize.medium.corner, style: .continuous)
        TextField("", text: $text)
            // Drawn here: the system's own prompt pales whatever colour it is given.
            .background(alignment: .leading) {
                if text.isEmpty { Text(placeholder).foregroundStyle(Color(palette.placeholder)).lineLimit(1).allowsHitTesting(false).accessibilityHidden(true) }
            }
            .textFieldStyle(.plain).font(.system(size: 12.5)).foregroundStyle(Color(palette.title))
            .focused($focused).onSubmit(onSubmit)
            .padding(.horizontal, 9).frame(height: 28)
            .background(shape.fill(onCard ? Color(palette.box) : Color(palette.card).opacity(0.6)))
            .overlay(shape.strokeBorder(isError ? Color(palette.errorRing) : focused ? Color(palette.main) : Color(palette.fieldEdge), lineWidth: focused || isError ? 2 : 1)
                .allowsHitTesting(false))
            .accessibilityLabel(placeholder)
    }
}

/// A glyph alone, 28 pt square, filled only under the pointer.
struct SettingsIconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    init(_ symbol: String, _ label: String, action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.action = action
    }
    @Environment(\.dialogPalette) private var palette
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(palette.faint))
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: ButtonSize.medium.corner, style: .continuous).fill(hovered && enabled ? palette.hover : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
        .onHover { hovered = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// A list or form Settings opens over itself: its name, what it is for, what is in it, and ✕ (or Esc) to close it.
struct SettingsSheetFrame<Content: View, Tools: View>: View {
    let title: String
    let about: String
    var width: CGFloat = 520
    var height: CGFloat = 460
    let close: () -> Void
    @ViewBuilder let tools: Tools
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var scheme

    init(_ title: String, about: String = "", width: CGFloat = 520, height: CGFloat = 460, close: @escaping () -> Void,
         @ViewBuilder tools: () -> Tools = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.title = title
        self.about = about
        self.width = width
        self.height = height
        self.close = close
        self.tools = tools()
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.corner, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).textLine(15, 20, weight: .title).accessibilityAddTraits(.isHeader)
                    if !about.isEmpty { SettingsMessage(text: about) }
                }
                Spacer(minLength: 8)
                HStack(spacing: 8) {
                    tools
                    SettingsIconButton("xmark", "Close", action: close).keyboardShortcut(.cancelAction)
                }
                .padding(.top, -4)
            }
            .padding(.leading, 20).padding(.trailing, 12).padding(.top, 16).padding(.bottom, 14)
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .background(GlassSurface(corner: SettingsMetrics.corner, dark: scheme != .light))
        .overlay(shape.strokeBorder(Color(nsColor: SettingsPalette.edge), lineWidth: 1).allowsHitTesting(false))
        .settingsLook()
    }
}

/// The list in such a sheet: a box of rows that scrolls, or a line about what goes there.
struct SettingsSheetList<Rows: View>: View {
    let isEmpty: Bool
    let empty: String
    /// Scrolled to when it changes: the row just added.
    var newest: UUID?
    @ViewBuilder let rows: Rows

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                if !isEmpty { SettingsCard { rows }.padding(.horizontal, 20).padding(.bottom, 20) }
            }
            // The sheet's width even while empty: an empty list took its content's width, and the line laid over it
            // came out one letter a line (bug-2046).
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                if isEmpty {
                    Text(empty).textLine(13, 19).foregroundStyle(Color.settingsFaint).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 320).padding(.bottom, 24)
                }
            }
            .onChange(of: newest) { _, id in
                if let id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
            }
        }
    }
}

/// The note along such a sheet's foot.
struct SettingsSheetNote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsCardDivider()
            SettingsMessage(text: text).padding(.horizontal, 20).padding(.vertical, 14)
        }
    }
}

/// A SwiftUI block in the form, as tall as it wants to be. What it holds can grow by itself, as Performance does with its first
/// reading: it stays at the top meanwhile, and `resized` asks for the new height.
final class SettingsBlockView: NSHostingView<AnyView> {
    var resized: () -> Void = {}

    convenience init(_ content: some View) { self.init(rootView: AnyView(content.frame(minHeight: 0, maxHeight: .infinity, alignment: .top))) }
    required init(rootView: AnyView) {
        super.init(rootView: rootView)
        sizingOptions = [.intrinsicContentSize]
    }
    required init?(coder: NSCoder) { fatalError() }

    func height(width: CGFloat) -> CGFloat {
        if frame.width != width { setFrameSize(NSSize(width: width, height: max(1, frame.height))) }
        return max(1, intrinsicContentSize.height)
    }

    // The next turn: a layout asked for within this one is dropped.
    override func layout() {
        super.layout()
        if abs(height(width: frame.width) - frame.height) > 0.5 { DispatchQueue.main.async { [weak self] in self?.resized() } }
    }
}
