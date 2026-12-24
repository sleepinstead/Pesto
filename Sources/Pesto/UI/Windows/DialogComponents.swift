import AppKit
import SwiftUI

/// The measures of a dialog's card.
enum DialogMetrics {
    static let width: CGFloat = 388
    static let inset: CGFloat = 20
    static let corner: CGFloat = 14
    /// Between a dialog's parts: its heading, what it asks and its buttons.
    static let gap: CGFloat = 18
    static let fieldHeight: CGFloat = 36
    static let fieldCorner: CGFloat = 10
    static let boxCorner: CGFloat = 10
    static let tile: CGFloat = 40
}

private struct DialogPaletteKey: EnvironmentKey {
    static let defaultValue = DialogPalette.dark
}

extension EnvironmentValues {
    /// The colours a dialog's card and buttons draw in: the dark ones unless the dialog sets the light ones (bug-990).
    var dialogPalette: DialogPalette {
        get { self[DialogPaletteKey.self] }
        set { self[DialogPaletteKey.self] = newValue }
    }
}

/// Text on lines `line` tall, the room shared above and below each as a design's line height does.
private struct LineHeight: ViewModifier {
    let font: NSFont
    let line: CGFloat
    func body(content: Content) -> some View {
        let extra = max(0, line - ceil(font.ascender - font.descender + font.leading))
        content.font(Font(font)).lineSpacing(extra).padding(.vertical, extra / 2)
    }
}

extension View {
    func textLine(_ size: CGFloat, _ line: CGFloat, weight: NSFont.Weight = .regular) -> some View {
        modifier(LineHeight(font: .systemFont(ofSize: size, weight: weight), line: line))
    }
}

extension NSFont.Weight {
    /// Between semibold and bold: the title of a dialog, a page of Settings and its sections.
    static let title = NSFont.Weight(0.35)
}

/// An SF Symbol, through NSImage: SwiftUI's Image(systemName:) draws nothing in a view cached to a bitmap (the dialog
/// snapshots).
struct PestoSymbol: View {
    let name: String
    let size: CGFloat
    var weight = NSFont.Weight.medium

    var body: some View {
        Image(nsImage: Self.image(name, size, weight)).renderingMode(.template)
    }

    static func image(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: weight)) ?? NSImage()
    }
}

/// The card a dialog draws on.
struct DialogSurface: ViewModifier {
    @Environment(\.dialogPalette) private var palette

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: DialogMetrics.corner, style: .continuous)
        content
            .background(GlassSurface(corner: DialogMetrics.corner, dark: palette.isDark))
            .overlay(shape.strokeBorder(palette.edge, lineWidth: 1).allowsHitTesting(false))
            .environment(\.colorScheme, palette.isDark ? .dark : .light)
    }
}

/// The square of colour at a dialog's top left, with what it is about on it. In its main button's colours.
struct DialogTile: View {
    let symbol: String
    var kind = TileKind.main
    var size: CGFloat = DialogMetrics.tile
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.275, style: .continuous)
            .fill(Color(palette.tile(kind).fill))
            .frame(width: size, height: size)
            .overlay(PestoSymbol(name: symbol, size: size * 0.44).foregroundStyle(Color(palette.tile(kind).glyph)))
            .accessibilityHidden(true)
    }
}

/// Pesto's icon (or an app's) with its art `size` across: macOS's grid keeps the art in the middle 824 of its 1024 px.
struct DialogAppIcon: View {
    var image: NSImage = NSApp.applicationIconImage
    var size: CGFloat = DialogMetrics.tile

    var body: some View {
        let full = size * 1024 / 824
        Image(nsImage: image).resizable().interpolation(.high)
            .frame(width: full, height: full)
            .padding((size - full) / 2)
            .accessibilityHidden(true)
    }
}

/// A dialog's title and what it says under it, beside what it is about.
struct DialogHeading<Lead: View>: View {
    let title: String
    let message: String
    @ViewBuilder let lead: Lead
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        HStack(alignment: message.isEmpty ? .center : .top, spacing: 14) {
            lead
            VStack(alignment: .leading, spacing: 5) {
                // A site's own hyphen is no place to break its name.
                Text(title.replacingOccurrences(of: "-", with: "\u{2011}")).textLine(16, 21, weight: .title).tracking(-0.19).foregroundStyle(Color(palette.title))
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(.isHeader)
                if !message.isEmpty {
                    Text(message).textLine(13, 19).foregroundStyle(Color(palette.body))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A dialog that asks for something: heading, what it asks, and Cancel and one button, each half as wide as the card.
struct DialogForm<Lead: View, Content: View>: View {
    let title: String
    let message: String
    let action: String
    let enabled: Bool
    var width: CGFloat = DialogMetrics.width
    let onAction: () -> Void
    let onCancel: () -> Void
    @ViewBuilder let lead: Lead
    @ViewBuilder let content: Content
    private let palette = DialogPalette.app

    init(title: String, message: String, action: String, enabled: Bool, width: CGFloat = DialogMetrics.width,
         onAction: @escaping () -> Void, onCancel: @escaping () -> Void, @ViewBuilder lead: () -> Lead, @ViewBuilder content: () -> Content) {
        self.title = title
        self.message = message
        self.action = action
        self.enabled = enabled
        self.width = width
        self.onAction = onAction
        self.onCancel = onCancel
        self.lead = lead()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DialogMetrics.gap) {
            DialogHeading(title: title, message: message) { lead }
            content
            HStack(spacing: 10) {
                DialogButton(title: "Cancel", key: "esc", fills: true, action: onCancel).keyboardShortcut(.cancelAction)
                DialogButton(title: action, key: "↩", enabled: enabled, kind: .main, fills: true, action: onAction).keyboardShortcut(.defaultAction)
            }
        }
        .padding(DialogMetrics.inset)
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .modifier(DialogSurface())
        .environment(\.dialogPalette, palette)
    }
}

extension DialogForm where Lead == DialogTile {
    init(title: String, message: String, symbol: String, action: String, enabled: Bool, width: CGFloat = DialogMetrics.width,
         onAction: @escaping () -> Void, onCancel: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.init(title: title, message: message, action: action, enabled: enabled, width: width, onAction: onAction, onCancel: onCancel,
                  lead: { DialogTile(symbol: symbol) }, content: content)
    }
}

/// A line under a field, or what is wrong with it.
struct DialogNote: View {
    let text: String
    var isError = false
    @Environment(\.dialogPalette) private var palette
    init(_ text: String, isError: Bool = false) {
        self.text = text
        self.isError = isError
    }
    var body: some View {
        Text(text).textLine(12, 16).foregroundStyle(Color(isError ? palette.error : palette.faint)).fixedSize(horizontal: false, vertical: true)
    }
}

/// A field or row of choices under its name ("Name", "Color").
struct DialogLabeled<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content
    @Environment(\.dialogPalette) private var palette

    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label).textLine(12.5, 17, weight: .semibold).foregroundStyle(Color(palette.title))
            content
        }
    }
}

/// A dialog's text field, ringed while it has the keys and a red one while its text can't be used. The first
/// takes the keys as the dialog opens.
struct DialogTextField: View {
    @Binding var text: String
    let placeholder: String
    var width: CGFloat = DialogMetrics.width - 2 * DialogMetrics.inset
    var kind = DialogInputKind.text
    /// Off for a form's second field.
    var opensFocused = true
    var isError = false
    var onSubmit: (() -> Void)?
    @Environment(\.dialogPalette) private var palette
    @State private var focused: Bool?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DialogMetrics.fieldCorner, style: .continuous)
        let ringed = isError || focused ?? opensFocused
        let ring = isError ? palette.errorRing : palette.main
        DialogInputField(text: $text, placeholder: placeholder, width: width, ink: NSColor(palette.title), placeholderInk: NSColor(palette.placeholder), kind: kind,
                         opensFocused: opensFocused, onFocus: { focused = $0 }, onSubmit: onSubmit)
            .frame(width: width, height: DialogMetrics.fieldHeight)
            .background(shape.fill(Color(palette.box)))
            .overlay(shape.strokeBorder(ringed ? Color(ring) : Color(palette.fieldEdge), lineWidth: ringed ? 2 : 1).allowsHitTesting(false))
            .overlay {
                if ringed {
                    RoundedRectangle(cornerRadius: DialogMetrics.fieldCorner + 4, style: .continuous).strokeBorder(Color(ring).opacity(0.24), lineWidth: 4)
                        .padding(-4).allowsHitTesting(false)
                }
            }
    }
}

/// Rows in one box with hairlines between them.
struct DialogBox: View {
    let rows: [AnyView]
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DialogMetrics.boxCorner, style: .continuous)
        VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { i in
                if i > 0 { Rectangle().fill(palette.line).frame(height: 1).padding(.leading, 12) }
                rows[i].padding(.horizontal, 12).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            }
        }
        .foregroundStyle(Color(palette.title))
        .background(shape.fill(Color(palette.box)))
        .overlay(shape.strokeBorder(palette.line, lineWidth: 1).allowsHitTesting(false))
        .clipShape(shape)
    }
}

/// Pesto's switch: ink while it is on, its knob the other way round.
struct PestoSwitchStyle: ToggleStyle {
    var size = CGSize(width: 34, height: 20)
    /// Off where the row says it already: a style draws its label under `labelsHidden()` too.
    var showsLabel = true
    @Environment(\.dialogPalette) private var palette
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            if showsLabel { configuration.label }
            Capsule().fill(configuration.isOn ? Color(palette.main) : Color(palette.switchOff))
                .frame(width: size.width, height: size.height)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(configuration.isOn ? Color(palette.mainInk) : .white).padding(2).shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                }
                .opacity(enabled ? 1 : 0.45)
        }
        .animation(still ? nil : .easeOut(duration: 0.14), value: configuration.isOn)
        .contentShape(Rectangle())
        .onTapGesture { configuration.isOn.toggle() }
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// A row with a switch at its end ("Don’t show this again"); a click anywhere on it turns it.
struct DialogSwitchRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        DialogBox(rows: [AnyView(
            Toggle(isOn: $isOn) {
                Text(title).textLine(13, 18, weight: .medium).frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(PestoSwitchStyle())
        )])
    }
}

/// The eight colours in a row, the chosen one ringed and ticked.
struct DialogColorRow: View {
    @Binding var color: SpaceColor

    var body: some View {
        HStack(spacing: 0) {
            ForEach(SpaceColor.allCases, id: \.self) { c in
                if c != SpaceColor.allCases.first { Spacer(minLength: 0) }
                Button { color = c } label: {
                    Circle().fill(Color(hex: c.hex)).frame(width: 28, height: 28)
                        .overlay {
                            if c == color {
                                Circle().strokeBorder(Color(hex: c.hex), lineWidth: 2).padding(-4.5)
                                PestoSymbol(name: "checkmark", size: 12, weight: .bold).foregroundStyle(.white)
                            }
                        }
                        .contentShape(Circle().inset(by: -5))
                }
                .buttonStyle(.plain)
                .help(c.name)
                .accessibilityLabel(c.name)
                .accessibilityAddTraits(c == color ? [.isSelected] : [])
            }
        }
        .padding(.horizontal, 4.5)
        .padding(.vertical, 4.5)
        .animation(.easeOut(duration: 0.12), value: color)
    }
}

/// How a space's colour shows in a menu.
enum SpaceColorSwatch {
    static func image(_ c: SpaceColor) -> NSImage {
        NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            NSColor(Color(hex: c.hex)).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
    }
}

/// Pesto's button for any SwiftUI button: flat, one of the palette's kinds, in one of three sizes.
struct PestoButtonStyle: ButtonStyle {
    var kind = ButtonKind.grey
    var size = ButtonSize.large
    /// As wide as the room it gets, its title in the middle.
    var fills = false
    @Environment(\.dialogPalette) private var palette
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        let colors = enabled ? palette.button(kind) : palette.offButton
        let shape = RoundedRectangle(cornerRadius: size.corner, style: .continuous)
        configuration.label
            .font(.system(size: size.font, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(Color(colors.label))
            .padding(.horizontal, size.padding)
            .frame(maxWidth: fills ? .infinity : nil)
            .frame(height: size.height)
            .background(shape.fill(Color(colors.fill(hovered: hovered, pressed: configuration.isPressed))))
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: size.corner + 4, style: .continuous).strokeBorder(Color(palette.main), lineWidth: 2).padding(-4)
                }
            }
            .contentShape(shape)
            .onHover { hovered = $0 }
            .animation(.easeOut(duration: 0.1), value: hovered)
    }
}

/// A key as it shows on a button: Return as its arrow, any other as its letters.
struct KeyCap: View {
    let key: String
    let ink: Color
    let fill: Color
    var height: CGFloat = 18

    var body: some View {
        Group {
            if key == "↩" {
                PestoSymbol(name: "return", size: 9, weight: .bold)
            } else {
                Text(key).font(.system(size: 10.5, weight: .semibold))
            }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 4)
        .frame(minWidth: height)
        .frame(height: height)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(fill))
        .accessibilityHidden(true)
    }
}

struct DialogButton: View {
    let title: String
    var key = ""
    var enabled = true
    var kind = ButtonKind.grey
    var size = ButtonSize.large
    /// An SF Symbol before the title. Never with a key: one thing beside a title is enough.
    var symbol: String?
    var fills = false
    /// Never narrower than its title: a row of buttons that can't hold them all stacks instead.
    var keepsTitle = false
    let action: () -> Void
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        let colors = enabled ? palette.button(kind) : palette.offButton
        Button(action: action) {
            HStack(spacing: size.gap) {
                if let symbol, key.isEmpty { PestoSymbol(name: symbol, size: size.icon * 0.8, weight: .semibold) }
                Text(title).tracking(-0.065)
                if !key.isEmpty { KeyCap(key: key, ink: Color(colors.keyLabel), fill: Color(colors.keyCap), height: size.cap) }
            }
            .fixedSize(horizontal: keepsTitle, vertical: false)
        }
        .buttonStyle(PestoButtonStyle(kind: kind, size: size, fills: fills))
        .disabled(!enabled)
        .accessibilityLabel(title)
        .fixedSize(horizontal: !fills, vertical: true)
        .clickTarget(title)
    }
}

/// What an extension can do, on its install sheet (bug-998): a row for each permission, the lines Chromium puts under one
/// (its sites) under it.
struct DialogPermissionList: View {
    let lines: [ExtensionInstallAsk.Permission]
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        DialogBox(rows: lines.map { line in
            AnyView(HStack(alignment: .top, spacing: 10) {
                PestoSymbol(name: ExtensionPermissionSymbol.name(for: line.line), size: 13).foregroundStyle(Color(palette.body)).frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(line.line).textLine(13, 18)
                    ForEach(line.details.indices, id: \.self) { Text(line.details[$0]).textLine(12, 16).foregroundStyle(Color(palette.faint)) }
                }
                .fixedSize(horizontal: false, vertical: true)
            })
        })
    }
}

struct DialogScrollContent<Content: View>: NSViewRepresentable {
    let width: CGFloat
    let maximumHeight: CGFloat
    let content: () -> Content

    init(width: CGFloat, maximumHeight: CGFloat, @ViewBuilder content: @escaping () -> Content) {
        self.width = width
        self.maximumHeight = maximumHeight
        self.content = content
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.borderType = .noBorder
        scroll.horizontalScrollElasticity = .none
        scroll.documentView = NSHostingView(rootView: rooted(context))
        return scroll
    }

    /// A hosting view of its own starts from SwiftUI's defaults: the light card's words were drawn in the dark one's white.
    private func rooted(_ context: Context) -> AnyView {
        AnyView(content().frame(width: width, alignment: .leading).environment(\.dialogPalette, context.environment.dialogPalette))
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let host = scroll.documentView as? NSHostingView<AnyView> else { return }
        host.rootView = rooted(context)
        resize(scroll)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView scroll: NSScrollView, context: Context) -> CGSize? {
        resize(scroll)
    }

    @discardableResult
    private func resize(_ scroll: NSScrollView) -> CGSize {
        guard let host = scroll.documentView else { return .zero }
        let height = host.fittingSize.height
        host.setFrameSize(NSSize(width: width, height: height))
        scroll.hasVerticalScroller = height > maximumHeight
        scroll.contentView.scroll(to: NSPoint(x: 0, y: host.isFlipped ? 0 : max(0, height - maximumHeight)))
        return CGSize(width: width, height: min(height, maximumHeight))
    }
}

final class DialogPanel: NSPanel, SidebarAskedSheet {
    var onDismiss: (() -> Void)?
    /// Asked for over the floating sidebar's panel and hung on its browser window instead (bug-1519, bug-1841).
    private(set) var askedFromSidebar = false
    var handleKey: ((NSEvent) -> Bool)?
    private weak var owner: NSWindow?
    private var parentObserver: NSObjectProtocol?
    private(set) var isDismissing = false
    private var isClosed = false

    override var canBecomeKey: Bool { true }

    convenience init<Content: View>(over parent: NSWindow?, content: Content) {
        // Borderless: a titled sheet's own frame is light and rounds at 10 pt on macOS 14 and 15, so it showed white in the
        // card's rounder corners (bug-753). The shadow follows what the card draws.
        self.init(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        let host = NSHostingView(rootView: content)
        contentView = host
        setContentSize(host.fittingSize)
        // A child panel, the floating sidebar's, hands its sheets to the browser window (`host(for:)`).
        askedFromSidebar = parent.map { Self.host(for: $0) !== $0 } ?? false
        let parent = parent.map(Self.host(for:))
        owner = parent
        if let parent {
            parentObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: parent, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            }
        } else {
            center()
        }
    }

    /// The window a sheet asked for over `window` hangs on: a child panel's browser window (the floating sidebar's, bug-1519).
    static func host(for window: NSWindow) -> NSWindow {
        // A panel whose content is drawn in another window (the floating sidebar in the browser window) hangs its sheets there.
        var window = (window as? DialogHostingPanel)?.dialogHost ?? window
        if !((window as? DialogHostingPanel)?.coversParent ?? false),
           DialogHost.hangsOnParent(isPanel: window is NSPanel, hasParent: window.parent != nil), let parent = window.parent { window = parent }
        // Settings over the browser window holds its sheets while it is up.
        return window.childWindows?.first { ($0 as? DialogHostingPanel)?.coversParent == true } ?? window
    }

    func show() {
        if let owner {
            // The floating sidebar reads at willBeginSheet which sheet is coming (bug-1841).
            SheetBeginning.hanging(self) { owner.beginSheet(self) { [weak self] _ in self?.finishClose() } }
        } else {
            makeKeyAndOrderFront(nil)
        }
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, handleKey?(event) == true { return }
        super.sendEvent(event)
    }

    override func close() {
        guard !isClosed, !isDismissing else { return }
        isDismissing = true
        if let parent = sheetParent {
            parent.endSheet(self)
        } else {
            finishClose()
        }
    }

    private func finishClose() {
        guard !isClosed else { return }
        isClosed = true
        let dismissed = onDismiss
        onDismiss = nil
        handleKey = nil
        if let parentObserver { NotificationCenter.default.removeObserver(parentObserver) }
        parentObserver = nil
        orderOut(nil)
        super.close()
        dismissed?()
    }

    @discardableResult
    static func present<Content: View>(over parent: NSWindow, _ content: (@escaping () -> Void) -> Content) -> Bool {
        guard host(for: parent).attachedSheet == nil else { return false }
        var panel: DialogPanel?
        let window = DialogPanel(over: parent, content: content { panel?.close() })
        panel = window
        window.onDismiss = { panel = nil }
        window.show()
        return true
    }
}

/// A panel whose content may be drawn in another window, which then holds its sheets (DialogPanel.host(for:)).
protocol DialogHostingPanel: NSWindow {
    var dialogHost: NSWindow? { get }
    /// It lies over all of its browser window (Settings), so what is asked there is asked on it.
    var coversParent: Bool { get }
}

extension DialogHostingPanel {
    var coversParent: Bool { false }
}
