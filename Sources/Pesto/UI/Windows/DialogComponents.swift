import AppKit
import SwiftUI

/// The measures of a dialog's card, Dia's (its Create Profile dialog, 2x screenshot, 22 Dec 2026).
enum DialogMetrics {
    static let width: CGFloat = 387
    static let inset: CGFloat = 24
    static let top: CGFloat = 28
    static let bottom: CGFloat = 23
    static let corner: CGFloat = 11
    /// From what stands above the buttons to them.
    static let buttonGap: CGFloat = 24
    static let fieldHeight: CGFloat = 36
    static let control: CGFloat = 8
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

/// The card a dialog draws on.
struct DialogSurface: ViewModifier {
    var cornerRadius: CGFloat = DialogMetrics.corner
    @Environment(\.dialogPalette) private var palette

    func body(content: Content) -> some View {
        // No rounder than the sheet it covers: macOS 15's 10 pt sheet showed white in a 16 pt card's corners (bug-753).
        let shape = RoundedRectangle(cornerRadius: DialogCorner.radius(cornerRadius, macOSMajor: ProcessInfo.processInfo.operatingSystemVersion.majorVersion),
                                     style: .continuous)
        content
            .background(Color(palette.card), in: shape)
            .overlay(shape.strokeBorder(Color(palette.cardEdge), lineWidth: 1).allowsHitTesting(false))
            .environment(\.colorScheme, palette.isDark ? .dark : .light)
    }
}

/// A dialog's title and what it says under it.
struct DialogHeading: View {
    let title: String
    var message = ""
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color(palette.title))
                .fixedSize(horizontal: false, vertical: true)
            if !message.isEmpty {
                Text(message)
                    .font(.system(size: 13))
                    .lineSpacing(4)
                    .foregroundStyle(Color(palette.body))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 13)
            }
        }
    }
}

/// A dialog that asks for something: heading, what it asks, and Cancel and one button at the card's edges.
struct DialogForm<Content: View>: View {
    let title: String
    let message: String
    let action: String
    let enabled: Bool
    let width: CGFloat
    let onAction: () -> Void
    let onCancel: () -> Void
    @ViewBuilder let content: () -> Content
    private let palette = DialogPalette(dark: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) != .aqua)

    init(title: String, message: String, action: String, enabled: Bool, width: CGFloat = DialogMetrics.width,
         onAction: @escaping () -> Void, onCancel: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.message = message
        self.action = action
        self.enabled = enabled
        self.width = width
        self.onAction = onAction
        self.onCancel = onCancel
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DialogHeading(title: title, message: message).padding(.bottom, 24)
            content()
            HStack {
                DialogButton(title: "Cancel", key: "ESC", enabled: true, style: .secondary, action: onCancel).keyboardShortcut(.cancelAction)
                Spacer()
                DialogButton(title: action, key: "↩", enabled: enabled, style: .accent, action: onAction).keyboardShortcut(.defaultAction)
            }
            .padding(.top, DialogMetrics.buttonGap)
        }
        .padding(.horizontal, DialogMetrics.inset)
        .padding(.top, DialogMetrics.top)
        .padding(.bottom, DialogMetrics.bottom)
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .modifier(DialogSurface())
        .environment(\.dialogPalette, palette)
    }
}

/// Small print under a field.
struct DialogNote: View {
    let text: String
    @Environment(\.dialogPalette) private var palette
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 11)).foregroundStyle(Color(palette.keyLabel)).fixedSize(horizontal: false, vertical: true)
    }
}

/// The name of a field or row in a dialog ("Name", "Color").
struct DialogLabel: View {
    let text: String
    @Environment(\.dialogPalette) private var palette
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(palette.title)) }
}

/// A dialog's text field, with the blue ring while it has the keys. The first takes them as the dialog opens.
struct DialogTextField: View {
    @Binding var text: String
    let placeholder: String
    var width: CGFloat = DialogMetrics.width - 2 * DialogMetrics.inset
    var kind = DialogInputKind.text
    /// Off for a form's second field.
    var opensFocused = true
    var onSubmit: (() -> Void)?
    @Environment(\.dialogPalette) private var palette
    @State private var focused: Bool?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DialogMetrics.control, style: .continuous)
        let ringed = focused ?? opensFocused
        DialogInputField(text: $text, placeholder: placeholder, width: width, ink: NSColor(palette.fieldText), placeholderInk: NSColor(palette.placeholder), kind: kind,
                         opensFocused: opensFocused, onFocus: { focused = $0 }, onSubmit: onSubmit)
            .frame(width: width, height: DialogMetrics.fieldHeight)
            .background(shape.fill(Color(palette.fieldFill)))
            .overlay(shape.strokeBorder(Color(ringed ? palette.focusRing : palette.fieldEdge), lineWidth: ringed ? 2 : 1).allowsHitTesting(false))
    }
}

/// A row with a switch at its end ("Share data with current profile"); a click anywhere on it turns it.
struct DialogSwitchRow: View {
    let title: String
    @Binding var isOn: Bool
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DialogMetrics.control + 1, style: .continuous)
        HStack {
            Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Color(palette.title))
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn).toggleStyle(.switch).controlSize(.mini).labelsHidden().tint(Color(palette.focusRing))
        }
        .padding(.horizontal, 16)
        .frame(height: 47)
        .background(shape.fill(Color(palette.fieldFill)))
        .overlay(shape.strokeBorder(Color(palette.fieldEdge), lineWidth: 1).allowsHitTesting(false))
        .contentShape(shape)
        .onTapGesture { isOn.toggle() }
        .accessibilityElement(children: .combine)
    }
}

/// Dia's eight colours in a row, the chosen one ringed.
struct DialogColorRow: View {
    @Binding var color: SpaceColor

    var body: some View {
        HStack(spacing: 0) {
            ForEach(SpaceColor.allCases, id: \.self) { c in
                if c != SpaceColor.allCases.first { Spacer(minLength: 0) }
                Button { color = c } label: {
                    Circle().fill(SpaceColorSwatch.fill(c)).frame(width: 29, height: 29)
                        .overlay { if c == color { Circle().strokeBorder(Color(hex: c.swatchRing), lineWidth: 2).padding(-4) } }
                        .overlay { if c == color { Image(systemName: "pencil").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white) } }
                        .contentShape(Circle().inset(by: -5))
                }
                .buttonStyle(.plain)
                .help(c.name)
                .accessibilityLabel(c.name)
                .accessibilityAddTraits(c == color ? [.isSelected] : [])
            }
        }
        .padding(.horizontal, 4)
        .animation(.easeOut(duration: 0.12), value: color)
    }
}

/// How a space's colour shows as a swatch: flat, graphite lit from its top left, as Dia's.
enum SpaceColorSwatch {
    static func fill(_ c: SpaceColor) -> LinearGradient {
        let hexes = c == .graphite ? ["#676D73", "#303237"] : [c.hex, c.hex]
        return LinearGradient(colors: hexes.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// The swatch for a menu.
    static func image(_ c: SpaceColor) -> NSImage {
        NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            NSColor(Color(hex: c.hex)).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
    }
}

extension SpaceColor {
    var swatchRing: String { self == .graphite ? "#8A8C90" : hex }
}

/// The button as it is drawn: `.plain` fades a disabled one, which took Create Space's grey title into its fill.
private struct DialogButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.85 : 1).contentShape(Rectangle())
    }
}

struct DialogButton: View {
    enum Style { case secondary, accent, destructive }
    /// Colours of its own in place of the dialog palette's, for a button off a dialog: fill, 1 pt edge, title, key and its badge, and what a hover lays over it.
    struct Colors: Equatable {
        var fill: Color
        var edge: Color
        var label: Color
        var key: Color
        var badge: Color
        var hover: Color
    }
    let title: String
    let key: String
    let enabled: Bool
    let style: Style
    var badge: CGSize?
    var colors: Colors?
    /// An SF Symbol before the title, in the title's ink (the home bar's "Open a tab or file" arrow).
    var symbol: String?
    var height: CGFloat = 34
    let action: () -> Void
    @State private var hovered = false
    @Environment(\.dialogPalette) private var palette

    init(title: String, key: String, enabled: Bool, style: Style, badge: CGSize? = nil, colors: Colors? = nil, symbol: String? = nil,
         height: CGFloat = 34, action: @escaping () -> Void) {
        self.title = title
        self.key = key
        self.enabled = enabled
        self.style = style
        self.badge = badge
        self.colors = colors
        self.symbol = symbol
        self.height = height
        self.action = action
    }

    private var labelColor: Color {
        if let colors { return colors.label }
        switch style {
        case .secondary: return Color(enabled ? palette.label : palette.labelDisabled)
        case .accent: return Color(enabled ? palette.accentLabel : palette.accentLabelDisabled)
        case .destructive: return .white
        }
    }
    private var keyColor: Color { colors?.key ?? (style == .secondary ? Color(palette.keyLabel) : labelColor.opacity(0.6)) }
    private var fillColor: Color {
        if let colors { return colors.fill }
        let hot = hovered && enabled
        switch style {
        case .secondary: return Color(hot ? palette.secondaryHover : palette.secondaryFill)
        case .accent: return Color(!enabled ? palette.accentDisabled : hot ? palette.accentHover : palette.accentFill)
        case .destructive: return Color(hot ? palette.destructiveHover : palette.destructiveFill)
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DialogMetrics.control, style: .continuous)
        Button(action: action) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    if let symbol { Image(systemName: symbol).font(.system(size: 10, weight: .medium)) }
                    if !title.isEmpty { Text(title).font(.system(size: 13, weight: .medium)) }
                }
                .foregroundStyle(labelColor)
                keyView
            }
            .padding(.horizontal, 14)
            .frame(height: height)
            .background(shape.fill(fillColor))
            .overlay(shape.strokeBorder(colors?.edge ?? .clear, lineWidth: 1))
            .overlay(shape.fill(hovered && enabled ? colors?.hover ?? .clear : .clear).allowsHitTesting(false))
        }
        .opacity(!enabled && style == .destructive ? 0.5 : 1)
        .buttonStyle(DialogButtonStyle())
        .disabled(!enabled)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.1), value: hovered)
        .accessibilityLabel(title)
        .fixedSize()
        .clickTarget(title)
    }

    /// Return shows as a bare glyph, a named key (ESC) in a thin box.
    @ViewBuilder private var keyView: some View {
        if key == "↩" {
            Image(systemName: "return").font(.system(size: 11, weight: .medium)).foregroundStyle(keyColor)
        } else if !key.isEmpty {
            let shape = RoundedRectangle(cornerRadius: 3.5, style: .continuous)
            Text(key).font(.system(size: 9, weight: .bold)).foregroundStyle(keyColor)
                .frame(width: badge?.width ?? 26, height: badge?.height ?? 16)
                .background(shape.fill(colors?.badge ?? .clear))
                .overlay(shape.strokeBorder(colors == nil ? Color(palette.keyEdge) : .clear, lineWidth: 1))
        }
    }
}

/// Dia's "It can:" box on its install sheet (2x capture, 30 Nov 2026; a screenshot, so to about half a point), drawn on
/// Arc's card for Pesto's install sheet (bug-998): the heading's caps 12.5 pt and its ink 11 pt into the box, a bulleted line
/// per permission in 13 pt on a 20 pt pitch with the bullets 18.5 pt and their text 27 pt in, the last line's descenders
/// 7.5 pt above the box's bottom, 8 pt corners, and a fill a little lighter than the card (`DialogPalette.listFill`). The
/// lines Chromium puts under a permission (its sites) follow it in 12 pt.
struct DialogListBox: View {
    let heading: String
    let lines: [ExtensionInstallAsk.Permission]
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(heading)
            ForEach(lines.indices, id: \.self) { index in
                HStack(alignment: .firstTextBaseline, spacing: 3.5) {
                    Text("•")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lines[index].line).fixedSize(horizontal: false, vertical: true)
                        ForEach(lines[index].details.indices, id: \.self) { detail in
                            Text(lines[index].details[detail]).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.leading, 7)
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(Color(palette.body))
        .padding(.horizontal, 10)
        .padding(.top, 9)
        .padding(.bottom, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(palette.listFill)))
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
        scroll.documentView = NSHostingView(rootView: AnyView(content().frame(width: width, alignment: .leading)))
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let host = scroll.documentView as? NSHostingView<AnyView> else { return }
        host.rootView = AnyView(content().frame(width: width, alignment: .leading))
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
        self.init(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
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
        if let drawnIn = (window as? DialogHostingPanel)?.dialogHost { return drawnIn }
        guard DialogHost.hangsOnParent(isPanel: window is NSPanel, hasParent: window.parent != nil), let parent = window.parent else { return window }
        return parent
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
}

extension Color {
}
