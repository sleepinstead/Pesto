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

    /// A small button beside the title.
    let link: Link?

    /// A line in a box: whose password it is.
    let detail: Detail?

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

    /// The app's appearance, read when its window is made: dark in Dark mode, light in Light (bug-990).
    private(set) var palette = DialogPalette.dark

    private var presentedWindow: DialogPanel?

    private var completion: ((NSApplication.ModalResponse) -> Void)?

    private var runningModal = false

    private var result = NSApplication.ModalResponse.abort

    init(title: String, message: String = "", actions: [DialogAction] = [DialogAction("OK")],
         input: String? = nil, placeholder: String = "", requiresInput: Bool = false, inputKind: DialogInputKind = .text, suppressionTitle: String? = nil,
         icon: Icon = .note, list: ListBox? = nil, link: Link? = nil, detail: Detail? = nil, width: CGFloat = DialogMetrics.width) {
        self.title = title
        self.message = message
        self.actions = DialogActions(actions)
        self.icon = icon
        self.list = list
        self.link = link
        self.detail = detail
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
    /// What the dialog is about, at its top left.
    enum Icon: Equatable {
        /// An SF Symbol on a tile of colour, grey without one.
        case tile(String, TileKind)
        /// An app's icon: Pesto's own, or the app a page becomes (Install Page as App…).
        case app(NSImage)
        /// Pesto's icon over the title, everything in the middle ("Quit Pesto?").
        case centredApp
        /// The install sheet (bug-998): the extension's icon (nil draws a placeholder), an arrow and Pesto's.
        case extensionInstall(NSImage?)

        /// Something Pesto says, with nothing to choose.
        static let note = Icon.tile("questionmark", .grey)
        static let delete = Icon.tile("trash", .red)

        /// The title and what is under it stand in the middle of the card.
        var isCentred: Bool {
            switch self {
            case .centredApp, .extensionInstall: return true
            case .tile, .app: return false
            }
        }
    }

    /// Lines in a box under the title: the install sheet's "It can:" (bug-998).
    struct ListBox {
        let heading: String
        let lines: [ExtensionInstallAsk.Permission]
    }

    struct Link {
        let title: String
        let open: () -> Void
    }

    struct Detail {
        let symbol: String
        let text: String
        let end: String
    }

    /// The privacy warning before a share link is made, worded for what is shared: "Folder", or "Split View" (bug-356, bug-600).
    static func shareLink(kind: String = "Folder") -> AppDialog {
        AppDialog(title: "Share this \(kind) with another Pesto user?",
                  message: "Anyone with the link can view this \(kind). The link holds a snapshot and won’t receive future updates.",
                  actions: [DialogAction("Copy Link"), .cancel], suppressionTitle: "Don’t show this again", icon: .tile("square.and.arrow.up", .main))
    }

    /// "Quit Pesto?" (General ▸ Warn before quitting). `tabs`: how many wait for the next start.
    static func quit(tabs: Int) -> AppDialog {
        AppDialog(title: "Quit Pesto?", message: QuitPrompt.message(tabs: tabs), actions: [DialogAction("Quit"), DialogAction("Stay", role: .cancel)],
                  icon: .centredApp)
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
            window = DialogPanel.host(for: window)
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
        palette = .app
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
        VStack(alignment: .leading, spacing: DialogMetrics.gap) {
            DialogScrollContent(width: room, maximumHeight: max(140, (NSScreen.main?.visibleFrame.height ?? 800) - 250)) {
                AppDialogDetails(dialog: dialog)
            }
            if dialog.input != nil {
                DialogTextField(text: Binding(get: { dialog.input ?? "" }, set: { dialog.input = $0 }), placeholder: dialog.placeholder, width: room, kind: dialog.inputKind)
            }
            if let title = dialog.suppressionTitle {
                DialogSwitchRow(title: title, isOn: $dialog.isSuppressed)
            }
            VStack(spacing: 8) {
                ForEach(dialog.actions.rows, id: \.self) { row in
                    // Titles too long for one row stack, the main button first: they ran off the card's edges.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { buttons(row, keepTitles: true) }
                        VStack(spacing: 8) { buttons(dialog.actions.stackedOrder.filter(row.contains)) }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DialogMetrics.inset)
        .frame(width: dialog.width)
        .fixedSize(horizontal: false, vertical: true)
        .modifier(DialogSurface())
        .environment(\.dialogPalette, dialog.palette)
    }

    private func buttons(_ order: [Int], keepTitles: Bool = false) -> some View {
        ForEach(order, id: \.self) { index in
            // With nothing to choose there is nothing to point at: one grey button.
            DialogButton(title: dialog.actions.buttons[index].title, key: dialog.actions.key(at: index), enabled: dialog.isEnabled(at: index),
                         kind: dialog.actions.buttons.count == 1 ? .grey : dialog.actions.kind(at: index), fills: true, keepsTitle: keepTitles) { dialog.select(index) }
        }
    }
}

/// A dialog's heading and what it lists.
private struct AppDialogDetails: View {
    let dialog: AppDialog
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: DialogMetrics.gap) {
            if dialog.icon.isCentred { centred } else {
                HStack(alignment: .center, spacing: 12) {
                    DialogHeading(title: dialog.title, message: dialog.message) { lead }
                    if let link = dialog.link { DialogLinkButton(link: link) }
                }
            }
            if let detail = dialog.detail {
                DialogBox(rows: [AnyView(HStack(spacing: 10) {
                    PestoSymbol(name: detail.symbol, size: 13).foregroundStyle(Color(palette.body)).frame(width: 18)
                    Text(detail.text).textLine(13, 18, weight: .medium).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
                    Text(detail.end).font(.system(size: 13)).foregroundStyle(Color(palette.body))
                })])
            }
            if let list = dialog.list { DialogPermissionList(lines: list.lines) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var lead: some View {
        switch dialog.icon {
        case .tile(let symbol, let kind): DialogTile(symbol: symbol, kind: kind)
        case .app(let image): DialogAppIcon(image: image)
        case .centredApp, .extensionInstall: EmptyView()
        }
    }

    private var centred: some View {
        VStack(spacing: 14) {
            if case .extensionInstall(let image) = dialog.icon { ExtensionInstallIcons(extensionIcon: image) } else { DialogAppIcon().frame(height: 48) }
            VStack(spacing: 4) {
                Text(dialog.title).textLine(16, 21, weight: .title).tracking(-0.19).foregroundStyle(Color(palette.title)).accessibilityAddTraits(.isHeader)
                let line = dialog.message.isEmpty ? dialog.list?.heading ?? "" : dialog.message
                if !line.isEmpty { Text(line).textLine(13, 19).foregroundStyle(Color(palette.body)) }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}

/// "Release notes ↗" beside the title of "Pesto … is available".
private struct DialogLinkButton: View {
    let link: AppDialog.Link
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        Button(action: link.open) {
            HStack(spacing: 4) {
                Text(link.title).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Color(palette.body))
                PestoSymbol(name: "arrow.up.right", size: 8, weight: .bold).foregroundStyle(Color(palette.body))
            }
        }
        .buttonStyle(PestoButtonStyle(size: .small))
        .fixedSize()
        .clickTarget(link.title)
    }
}

/// Over the install sheet (bug-998): the extension's icon and an arrow to Pesto's.
struct ExtensionInstallIcons: View {
    let extensionIcon: NSImage?
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        HStack(spacing: 16) {
            if let extensionIcon {
                Image(nsImage: extensionIcon).resizable().interpolation(.high).frame(width: 56, height: 56)
            } else {
                // Chromium gives every extension an icon, its puzzle piece when it has none; a made-up prompt has none.
                DialogTile(symbol: "puzzlepiece.extension", kind: .purple, size: 56)
            }
            PestoSymbol(name: "arrow.right", size: 17, weight: .semibold).foregroundStyle(Color(palette.faint))
            DialogAppIcon(size: 56)
        }
        .padding(.top, 4)
        .accessibilityHidden(true)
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
