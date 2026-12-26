import AppKit
import Observation
import SwiftUI

@MainActor
@Observable
final class AppDialog {
    let title: String

    let message: String

    var actions: DialogActions

    let picture: DialogPicture?

    let list: ListBox?

    /// A small button under the title.
    let link: Link?

    /// Lines it shows and doesn't ask for: whose password it is.
    let details: [Detail]

    let width: CGFloat

    var input: String?

    let placeholder: String

    /// The field's name, inside it at its left, and a letter on a tile there.
    let inputLabel: String
    let inputLetter: String

    let requiresInput: Bool

    /// What the field takes: plain text, a secret it doesn't show, or a code macOS offers to fill in.
    let inputKind: DialogInputKind

    let suppressionTitle: String?

    var isSuppressed = false

    /// The default button is off, and Return does nothing, while this is set: the install sheet's first half second (bug-998).
    var holdsDefault = false

    /// A download under way in the buttons' place: its name and percent. Esc still takes the dialog down.
    var progress: Progress?

    /// Asked before a button takes the dialog down: true when it stays up.
    var staysOpen: ((Int) -> Bool)?

    /// A key besides Return that presses the first button, auto-repeats aside: ⌘Q again on "Quit Pesto?", as in Arc.
    var firstButtonKey: ((NSEvent) -> Bool)?

    /// The app's appearance, read when its window is made: dark in Dark mode, light in Light (bug-990).
    private(set) var palette = DialogPalette.dark

    private var presentedWindow: DialogPanel?

    private var completion: ((NSApplication.ModalResponse) -> Void)?

    private var runningModal = false

    private var result = NSApplication.ModalResponse.abort

    init(title: String, message: String = "", actions: [DialogAction] = [DialogAction("OK")],
         input: String? = nil, inputLabel: String = "", inputLetter: String = "", placeholder: String = "", requiresInput: Bool = false,
         inputKind: DialogInputKind = .text, suppressionTitle: String? = nil, picture: DialogPicture? = nil, list: ListBox? = nil, link: Link? = nil,
         details: [Detail] = [], width: CGFloat = DialogMetrics.width) {
        self.title = title
        self.message = message
        self.actions = DialogActions(actions)
        self.picture = picture
        self.list = list
        self.link = link
        self.details = details
        self.width = width
        self.input = input
        self.placeholder = placeholder
        self.inputLabel = inputLabel
        self.inputLetter = inputLetter
        self.requiresInput = requiresInput
        self.inputKind = inputKind
        self.suppressionTitle = suppressionTitle
    }

    convenience init(error: Error) {
        let error = error as NSError
        self.init(title: error.localizedDescription, message: error.localizedRecoverySuggestion ?? error.localizedFailureReason ?? "", picture: .problem)
    }
}

extension AppDialog {
    /// Lines under the title: the install sheet's "It can:" (bug-998).
    struct ListBox {
        let heading: String
        let lines: [ExtensionInstallAsk.Permission]
    }

    struct Link {
        let title: String
        let open: () -> Void
    }

    struct Detail: Hashable {
        let label: String
        let value: String
    }

    struct Progress: Equatable {
        let title: String
        let percent: Int
    }

    /// The privacy warning before a share link is made, worded for what is shared: "folder", or "split view" (bug-356, bug-600).
    static func shareLink(kind: String = "folder") -> AppDialog {
        AppDialog(title: "Share this \(kind) with a link?", message: "Anyone with the link can view this copy.",
                  actions: [DialogAction("Copy Link"), .cancel], suppressionTitle: "Don’t show this again",
                  picture: .glyph(kind == "folder" ? .folder : .splitView))
    }

    /// "Quit Pesto?" (General ▸ Warn before quitting). `tabs`: how many wait for the next start.
    static func quit(tabs: Int) -> AppDialog {
        AppDialog(title: "Quit Pesto?", message: QuitPrompt.message(tabs: tabs), actions: [DialogAction("Quit"), DialogAction("Stay", role: .cancel)],
                  picture: .pesto)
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
            if progress != nil {
                guard [36, 53, 76].contains(event.keyCode) else { return false }
                if event.keyCode == 53 { close() }
                return true
            }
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
        if index == actions.defaultIndex, inputKind == .oneTimeCode, !VerificationCodeText.isComplete(input ?? "") { return false }
        return actions.isEnabled(at: index, input: input, requiresInput: requiresInput, held: holdsDefault)
    }

    func select(_ index: Int) {
        guard let window = presentedWindow, !window.isDismissing, actions.buttons.indices.contains(index),
              isEnabled(at: index), staysOpen?(index) != true else { return }
        result = NSApplication.ModalResponse(rawValue: NSApplication.ModalResponse.alertFirstButtonReturn.rawValue + index)
        window.close()
    }
}

private struct AppDialogView: View {
    @Bindable var dialog: AppDialog

    private var text: Binding<String> { Binding(get: { dialog.input ?? "" }, set: { dialog.input = $0 }) }

    var body: some View {
        DialogCard(width: dialog.width, palette: dialog.palette) {
            DialogScrollContent(width: dialog.width - 2 * DialogMetrics.inset, maximumHeight: max(140, (NSScreen.main?.visibleFrame.height ?? 800) - 250)) {
                VStack(alignment: .leading, spacing: 0) {
                    DialogHeading(title: dialog.title, message: dialog.message.isEmpty ? dialog.list?.heading ?? "" : dialog.message, picture: dialog.picture, link: dialog.link)
                    if let list = dialog.list { DialogPermissionList(lines: list.lines).padding(.top, DialogMetrics.gap) }
                }
            }
            .dialogPart(0)
            if dialog.input != nil || !dialog.details.isEmpty {
                VStack(spacing: DialogMetrics.rowGap) {
                    ForEach(dialog.details, id: \.self) { DialogDetailRow(label: $0.label, value: $0.value) }
                    if dialog.input != nil {
                        if dialog.inputKind == .oneTimeCode { DialogCodeField(text: Binding(get: { text.wrappedValue }, set: { text.wrappedValue = VerificationCodeText.clean($0) })) }
                        else { DialogTextField(text: text, label: dialog.inputLabel, placeholder: dialog.placeholder, letter: dialog.inputLetter, kind: dialog.inputKind) }
                    }
                }
                .dialogPart(1)
            }
            if let title = dialog.suppressionTitle { DialogTickRow(title: title, isOn: $dialog.isSuppressed).dialogPart(1) }
            Group {
                if let progress = dialog.progress { DialogProgressBar(progress: progress) } else { answers }
            }
            .dialogPart(2)
        }
    }

    private var answers: some View {
        VStack(spacing: DialogMetrics.rowGap) {
            ForEach(dialog.actions.rows, id: \.self) { row in
                // Titles too long for one row stack, the main button first: they ran off the card's edges.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DialogMetrics.rowGap) { buttons(row, keepTitles: true) }
                    VStack(spacing: DialogMetrics.rowGap) { buttons(dialog.actions.stackedOrder.filter(row.contains)) }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func buttons(_ order: [Int], keepTitles: Bool = false) -> some View {
        ForEach(order, id: \.self) { index in
            DialogButton(title: dialog.actions.buttons[index].title, key: dialog.actions.key(at: index), enabled: dialog.isEnabled(at: index),
                         kind: dialog.actions.kind(at: index), size: .dialog, fills: true, keepsTitle: keepTitles, leads: true) { dialog.select(index) }
        }
    }
}

/// A download filling a button's place, its words turned over where it has come to.
private struct DialogProgressBar: View {
    let progress: AppDialog.Progress
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ButtonSize.dialog.corner, style: .continuous), part = Double(progress.percent) / 100
        ZStack {
            words(palette.title).background(Color(palette.button(.grey).rest))
            words(palette.mainInk).background(Color(palette.main))
                .mask(alignment: .leading) { GeometryReader { Rectangle().frame(width: $0.size.width * part) } }
        }
        .animation(.easeOut(duration: 0.2), value: progress)
        .frame(height: ButtonSize.dialog.height)
        .clipShape(shape)
        .accessibilityElement()
        .accessibilityLabel(progress.title)
        .accessibilityValue("\(progress.percent) percent")
    }

    private func words(_ ink: RGB) -> some View {
        HStack {
            Text(progress.title)
            Spacer(minLength: 10)
            Text("\(progress.percent) %").monospacedDigit()
        }
        .font(.system(size: ButtonSize.dialog.font, weight: .semibold)).tracking(-0.08)
        .foregroundStyle(Color(ink))
        .padding(.horizontal, ButtonSize.dialog.padding)
        .frame(maxHeight: .infinity)
    }
}

enum DialogInputKind { case text, secure, oneTimeCode }

/// Native AppKit text input for `AppDialog` so typing, clicking anywhere in the box,
/// and Edit-menu shortcuts (`⌘V`, `⌘A`, `⌘C`, `⌘Z`) work reliably inside sheet `NSPanel`s.
struct DialogInputField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    /// What VoiceOver calls it.
    var name = ""
    /// Where its text starts.
    var leading: CGFloat = DialogMetrics.rowInset
    var font = DialogInputContainer.usual
    var ink = NSColor.white
    var placeholderInk: NSColor?
    var kind = DialogInputKind.text
    var opensFocused = true
    var onFocus: ((Bool) -> Void)?
    var onSubmit: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(text: $text, onSubmit: onSubmit) }

    func makeNSView(context: Context) -> DialogInputContainer {
        let container = DialogInputContainer(placeholder: placeholder, leading: leading, font: font, ink: ink, placeholderInk: placeholderInk, kind: kind, opensFocused: opensFocused)
        container.onFocus = onFocus
        if !name.isEmpty { container.field.setAccessibilityLabel(name) }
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
    private let leading: CGFloat
    private var watch: NSKeyValueObservation?
    var onFocus: ((Bool) -> Void)?

    static let usual = NSFont.systemFont(ofSize: 13.5)

    init(placeholder: String, leading: CGFloat = DialogMetrics.rowInset, font: NSFont = DialogInputContainer.usual, ink: NSColor = .white, placeholderInk: NSColor? = nil, kind: DialogInputKind = .text, opensFocused: Bool = true) {
        self.opensFocused = opensFocused
        field = kind == .secure ? NSSecureTextField() : NSTextField()
        self.leading = leading
        super.init(frame: NSRect(x: 0, y: 0, width: DialogMetrics.width - 2 * DialogMetrics.inset, height: DialogMetrics.fieldHeight))
        if kind == .oneTimeCode { field.contentType = .oneTimeCode }
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = font
        field.textColor = ink
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [.font: font, .foregroundColor: placeholderInk ?? ink.withAlphaComponent(0.45)]
        )
        addSubview(field)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let lineHeight = ceil(field.fittingSize.height)
        // A field keeps 2 pt of its own at each side.
        let x = max(0, leading - 2)
        field.frame = NSRect(x: x, y: floor((bounds.height - lineHeight) / 2), width: max(0, bounds.width - x - DialogMetrics.rowInset + 2), height: lineHeight)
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
