import AppKit
import Observation
import SwiftUI

@MainActor
@Observable
final class AppDialog {
    let title: String

    let message: String

    let actions: DialogActions

    let icon: Icon

    let list: ListBox?

    let width: CGFloat

    var input: String?

    let placeholder: String

    let requiresInput: Bool

    /// What the field takes: plain text, a secret it doesn't show, or a code macOS offers to fill in.
    let inputKind: DialogInputKind

    let suppressionTitle: String?

    var isSuppressed = false

    /// The default button is off, and Return does nothing, while this is set: the install sheet's first half second (bug-998).
    var holdsDefault = false

    /// A key besides Return that presses the first button, auto-repeats aside: ⌘Q again on "Quit Pesto?", as in Arc.
    var firstButtonKey: ((NSEvent) -> Bool)?

    /// Arc's sheet in the app's appearance, read when its window is made: dark in Dark mode, light in Light (bug-990).
    private(set) var palette = DialogPalette.dark

    private var presentedWindow: DialogPanel?

    private var completion: ((NSApplication.ModalResponse) -> Void)?

    private var runningModal = false

    private var result = NSApplication.ModalResponse.abort

    init(title: String, message: String = "", actions: [DialogAction] = [DialogAction("OK")],
         input: String? = nil, placeholder: String = "", requiresInput: Bool = false, inputKind: DialogInputKind = .text, suppressionTitle: String? = nil,
         icon: Icon = .none, list: ListBox? = nil, width: CGFloat = DialogMetrics.width) {
        self.title = title
        self.message = message
        self.actions = DialogActions(actions)
        self.icon = icon
        self.list = list
        self.width = width
        self.input = input
        self.placeholder = placeholder
        self.requiresInput = requiresInput
        self.inputKind = inputKind
        self.suppressionTitle = suppressionTitle
    }

    convenience init(error: Error) {
        let error = error as NSError
        self.init(title: error.localizedDescription, message: error.localizedRecoverySuggestion ?? error.localizedFailureReason ?? "")
    }
}

extension AppDialog {
    enum Icon: Equatable {
        case none
        /// The install sheet (bug-998): Pesto's icon, an arrow to it, and the extension's icon (nil draws a placeholder).
        case extensionInstall(NSImage?)
        /// The save-password sheet (bug-1513): a key on a tile.
        case passwordKey
        /// The app a page becomes (Install Page as App…).
        case app(NSImage)
    }

    /// Lines in a box under the title, in Dia's style: the install sheet's "It can:" (bug-998).
    struct ListBox {
        let heading: String
        let lines: [ExtensionInstallAsk.Permission]
    }

    /// The privacy warning before a share link is made, worded for what is shared: "Folder", or "Split View" (bug-356, bug-600).
    static func shareLink(kind: String = "Folder") -> AppDialog {
        AppDialog(title: "Share this \(kind) with another Pesto user?",
                  message: "Anyone with the link can paste it into Pesto’s address bar to view this \(kind). The link contains a snapshot and won’t receive future updates.",
                  actions: [DialogAction("Copy Link to \(kind)"), .cancel], suppressionTitle: "Don’t show this again")
    }

    /// "Quit Pesto?", with a switch that turns the question off (General ▸ Warn before quitting).
    static func quit() -> AppDialog {
        AppDialog(title: "Quit Pesto?", actions: [DialogAction("Quit"), .cancel],
                  suppressionTitle: "Don’t ask again")
    }

    static var parentWindow: NSWindow? { parentWindow(fitting: 0) }

    /// The window a dialog `width` wide hangs from: the key or main window, else the frontmost, that is that wide.
    /// A sheet wider than its window hangs off both sides (the 450 pt "Downloads in progress" over the 270 pt
    /// updater window, X 17 Nov 2026). Without one that wide, the first that can hold a sheet.
    static func parentWindow(fitting width: CGFloat) -> NSWindow? {
        let candidates = [NSApp.keyWindow, NSApp.mainWindow].compactMap { $0 } + NSApp.orderedWindows
        var narrower: NSWindow?
        for candidate in candidates {
            var window = candidate
            while let parent = window.parent { window = parent }
            guard window.isVisible && window.canBecomeMain else { continue }
            if window.frame.width >= width { return window }
            if narrower == nil { narrower = window }
        }
        return narrower
    }

    @discardableResult
    func runModal() -> NSApplication.ModalResponse {
        runModal(over: Self.parentWindow(fitting: width))
    }

    @discardableResult
    func runModal(over parent: NSWindow?) -> NSApplication.ModalResponse {
        if let parent, DialogPanel.host(for: parent).attachedSheet != nil { return .abort }
        let window = prepareWindow(over: parent)
        runningModal = true
        Self.presented = self
        window.show()
        let response = NSApp.runModal(for: window)
        runningModal = false
        window.close()
        return response
    }

    /// The dialog's window while it shows, for test hooks.
    var window: DialogPanel? { presentedWindow }

    func present(over parent: NSWindow, completion: @escaping (NSApplication.ModalResponse) -> Void) {
        guard DialogPanel.host(for: parent).attachedSheet == nil else {
            completion(.abort)
            return
        }
        self.completion = completion
        Self.presented = self
        prepareWindow(over: parent).show()
    }

    /// The dialog last presented, for tests.
    static weak var presented: AppDialog?

    /// Takes a presented sheet down as if nothing was chosen: its completion gets `.abort`.
    func close() { presentedWindow?.close() }

    func prepareWindow(over parent: NSWindow? = nil) -> DialogPanel {
        if let window = presentedWindow { return window }
        result = .abort
        palette = DialogPalette(dark: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) != .aqua)
        let window = DialogPanel(over: parent, content: AppDialogView(dialog: self))
        window.title = title
        window.onDismiss = { [self] in
            presentedWindow = nil
            let done = completion
            completion = nil
            if runningModal { NSApp.stopModal(withCode: result) }
            done?(result)
        }
        // The panel sees a key before its field and the field's input method do.
        window.handleKey = { [weak self] event in
            guard let self else { return false }
            if !event.isARepeat, firstButtonKey?(event) == true {
                select(0)
                return true
            }
            let hasMarkedText = (event.window?.firstResponder as? NSTextInputClient)?.hasMarkedText() == true
            switch actions.keyOutcome(keyCode: event.keyCode, modifiers: event.modifierFlags.rawValue, hasMarkedText: hasMarkedText) {
            case .press(let index):
                select(index)
                return true
            case .swallow:
                return true
            case nil:
                return false
            }
        }
        presentedWindow = window
        return window
    }

    /// Whether the button at `index` takes a click or its key now.
    func isEnabled(at index: Int) -> Bool {
        actions.isEnabled(at: index, input: input, requiresInput: requiresInput, held: holdsDefault)
    }

    func select(_ index: Int) {
        guard let window = presentedWindow, !window.isDismissing, actions.buttons.indices.contains(index),
              isEnabled(at: index) else { return }
        result = NSApplication.ModalResponse(rawValue: NSApplication.ModalResponse.alertFirstButtonReturn.rawValue + index)
        window.close()
    }
}

private struct AppDialogView: View {
    @Bindable var dialog: AppDialog

    private var room: CGFloat { dialog.width - 2 * DialogMetrics.inset }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DialogScrollContent(width: room, maximumHeight: max(140, (NSScreen.main?.visibleFrame.height ?? 800) - 250)) {
                details
            }
            if dialog.input != nil {
                DialogTextField(text: Binding(get: { dialog.input ?? "" }, set: { dialog.input = $0 }), placeholder: dialog.placeholder, width: room, kind: dialog.inputKind)
                    .padding(.top, 18)
            }
            if let title = dialog.suppressionTitle {
                DialogSwitchRow(title: title, isOn: $dialog.isSuppressed).padding(.top, 20)
            }
            // Cancel sits at the card's left edge, the rest at its right.
            // Titles too long for one row stack, the default button first: they ran off the card's edges.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    buttons(dialog.actions.leadingOrder)
                    Spacer(minLength: 0)
                    buttons(dialog.actions.trailingOrder)
                }
                VStack(alignment: .trailing, spacing: 8) { buttons(dialog.actions.displayOrder.reversed()) }
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, DialogMetrics.buttonGap)
        }
        .padding(.horizontal, DialogMetrics.inset)
        .padding(.top, DialogMetrics.top)
        .padding(.bottom, DialogMetrics.bottom)
        .frame(width: dialog.width)
        .fixedSize(horizontal: false, vertical: true)
        .modifier(DialogSurface())
        .environment(\.dialogPalette, dialog.palette)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            if case .extensionInstall(let image) = dialog.icon {
                ExtensionInstallIcons(extensionIcon: image)
                    .accessibilityHidden(true)
                    .padding(.bottom, 18)
            } else if dialog.icon == .passwordKey {
                PasswordKeyTile()
                    .accessibilityHidden(true)
                    .padding(.bottom, 16)
            } else if case .app(let image) = dialog.icon {
                Image(nsImage: image).resizable().interpolation(.high)
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
                    .padding(.bottom, 16)
            }
            DialogHeading(title: dialog.title, message: dialog.message)
            if let list = dialog.list {
                DialogListBox(heading: list.heading, lines: list.lines)
                    .padding(.top, 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func buttons(_ order: [Int]) -> some View {
        ForEach(order, id: \.self) { index in
            let action = dialog.actions.buttons[index]
            DialogButton(title: action.title, key: dialog.actions.key(at: index), enabled: dialog.isEnabled(at: index),
                         style: style(action.role)) { dialog.select(index) }
        }
    }

    private func style(_ role: DialogAction.Role) -> DialogButton.Style {
        switch role {
        case .primary: return .accent
        case .destructive: return .destructive
        case .secondary, .cancel: return .secondary
        }
    }
}

/// The key on the save-password sheet (bug-1513), on a tile in the dialog's own grey.
struct PasswordKeyTile: View {
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color(palette.fieldFill))
            .frame(width: 44, height: 44)
            .overlay(key.resizable().renderingMode(.template).scaledToFit().frame(height: 24).foregroundStyle(Color(palette.title)))
    }

    /// Through NSImage: SwiftUI's Image(systemName:) draws nothing in a view cached to a bitmap (the dialog snapshots).
    private var key: Image {
        Image(nsImage: NSImage(systemSymbolName: "key.fill", accessibilityDescription: nil) ?? NSImage())
    }
}

/// The row over Arc 1.176.0's install sheet (bug-998), from its 2x capture (30 Nov 2026; a screenshot, so to about half a
/// point): the app's icon with its art 62 pt across, an arrow pointing at it from the extension, and the extension's
/// icon in a 62 pt square, as Chromium's 128 px icons put their art in the middle 96 px (Snake's art is 47 pt). The arrow
/// is 25.5 × 20.5 pt with a 2.25 pt round stroke, 18.5 pt from the app's art and 17.75 pt from the extension's square.
struct ExtensionInstallIcons: View {
    let extensionIcon: NSImage?
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        HStack(spacing: 0) {
            // Pesto's icon, on macOS's icon grid, has its art in the middle 824 of its 1024 px, so a 77 pt square shows Arc's
            // 62 pt of art; the row lays out the art alone.
            Image(nsImage: NSApp.applicationIconImage).resizable()
                .frame(width: 77, height: 77)
                .padding(-7.5)
            InstallArrow()
                .stroke(Color(palette.arrow), style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
                .frame(width: 25.5, height: 20.5)
                .padding(.leading, 18.5)
                .padding(.trailing, 17.75)
            Group {
                if let extensionIcon {
                    Image(nsImage: extensionIcon).resizable().interpolation(.high)
                } else {
                    // Chromium gives every extension an icon, its puzzle piece when it has none; a made-up prompt has none.
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(palette.listFill))
                        .overlay(Image(systemName: "puzzlepiece.extension.fill").font(.system(size: 22)).foregroundStyle(Color(palette.arrow)))
                        .padding(7.75)
                }
            }
            .frame(width: 62, height: 62)
        }
    }

    /// A left arrow drawn for its stroke: the tip at the left, the head 11 pt long.
    private struct InstallArrow: Shape {
        func path(in rect: CGRect) -> Path {
            let inset = 1.125, mid = rect.midY
            var path = Path()
            path.move(to: CGPoint(x: rect.maxX - inset, y: mid))
            path.addLine(to: CGPoint(x: rect.minX + inset, y: mid))
            path.move(to: CGPoint(x: rect.minX + 11.25, y: rect.minY + inset))
            path.addLine(to: CGPoint(x: rect.minX + inset, y: mid))
            path.addLine(to: CGPoint(x: rect.minX + 11.25, y: rect.maxY - inset))
            return path
        }
    }
}

enum DialogInputKind { case text, secure, oneTimeCode }

/// Native AppKit text input for `AppDialog` so typing, clicking anywhere in the box,
/// and Edit-menu shortcuts (`⌘V`, `⌘A`, `⌘C`, `⌘Z`) work reliably inside sheet `NSPanel`s.
struct DialogInputField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let width: CGFloat
    var ink = NSColor.white
    var placeholderInk: NSColor?
    var kind = DialogInputKind.text
    var opensFocused = true
    var onFocus: ((Bool) -> Void)?
    var onSubmit: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(text: $text, onSubmit: onSubmit) }

    func makeNSView(context: Context) -> DialogInputContainer {
        let container = DialogInputContainer(placeholder: placeholder, width: width, ink: ink, placeholderInk: placeholderInk, kind: kind, opensFocused: opensFocused)
        container.onFocus = onFocus
        container.field.delegate = context.coordinator
        container.field.stringValue = text
        return container
    }

    func updateNSView(_ container: DialogInputContainer, context: Context) {
        context.coordinator.text = $text
        context.coordinator.onSubmit = onSubmit
        if container.field.stringValue != text {
            container.field.stringValue = text
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>
        var onSubmit: (() -> Void)?
        init(text: Binding<String>, onSubmit: (() -> Void)?) {
            self.text = text
            self.onSubmit = onSubmit
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.insertNewline(_:)), let onSubmit else { return false }
            onSubmit()
            return true
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            if text.wrappedValue != field.stringValue {
                text.wrappedValue = field.stringValue
            }
        }
    }
}

@MainActor
final class DialogInputContainer: NSView {
    let field: NSTextField
    private var didAutoFocus = false
    private let opensFocused: Bool
    private var watch: NSKeyValueObservation?
    var onFocus: ((Bool) -> Void)?

    init(placeholder: String, width: CGFloat, ink: NSColor = .white, placeholderInk: NSColor? = nil, kind: DialogInputKind = .text, opensFocused: Bool = true) {
        self.opensFocused = opensFocused
        field = kind == .secure ? NSSecureTextField() : NSTextField()
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: DialogMetrics.fieldHeight))
        if kind == .oneTimeCode { field.contentType = .oneTimeCode }
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13)
        field.textColor = ink
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: placeholderInk ?? ink.withAlphaComponent(0.45)]
        )
        addSubview(field)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let lineHeight = ceil(field.fittingSize.height)
        let insetX: CGFloat = 12
        field.frame = NSRect(x: insetX, y: floor((bounds.height - lineHeight) / 2),
                             width: max(0, bounds.width - insetX * 2), height: lineHeight)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window, !didAutoFocus else { return }
        didAutoFocus = true
        // A field that has the keys lends them to the window's field editor.
        watch = window.observe(\.firstResponder) { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self, let window = self.window else { return }
                let editor = window.firstResponder as? NSTextView
                self.onFocus?(editor?.delegate === self.field || window.firstResponder === self.field)
            }
        }
        guard opensFocused else { return }
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window, window.isVisible else { return }
            window.makeFirstResponder(self.field)
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(field)
        field.currentEditor()?.mouseDown(with: event)
    }
}
