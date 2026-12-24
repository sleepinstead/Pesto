import AppKit
import SwiftUI

/// Chromium's own dialogs, a website's sign-in and "Confirm Form Resubmission" over its page and chrome://extensions' Remove
/// over the window, asked in Pesto's design.
/// Chromium's window stays, unseen, and still owns the question: Pesto's card fills its fields and presses its buttons as
/// VoiceOver does. A dialog with anything Pesto doesn't know in it is left as Chromium draws it (PestoCore `EngineDialog`).
@MainActor
final class EnginePageDialog {
    private static var open: [ObjectIdentifier: EnginePageDialog] = [:]

    private let window: NSWindow
    private let elements: [NSAccessibilityProtocol]
    private let dialog: EngineDialog
    private var card: PageSheet?
    /// Over the window: a question about an extension.
    private var alert: AppDialog?
    private var panel: NSWindow?
    private var observers: [NSObjectProtocol] = []

    /// Called as Chromium shows `window` over a page of Pesto's.
    static func shown(_ window: NSWindow, over browser: NSWindow) {
        guard open[ObjectIdentifier(window)] == nil else { return }
        let elements = Self.elements(of: window)
        guard let dialog = EngineDialog(elements.map(Self.read)), let page = page(under: window, in: browser) else { return }
        let session = EnginePageDialog(window, elements, dialog)
        open[ObjectIdentifier(window)] = session
        session.show(over: page)
    }

    /// Called as Chromium shows `window`, a question about an extension, with no page under it.
    static func shown(_ window: NSWindow, overWindow browser: NSWindow) {
        guard open[ObjectIdentifier(window)] == nil else { return }
        let elements = Self.elements(of: window)
        guard let dialog = EngineDialog(elements.map(Self.read)), dialog.fields.isEmpty, DialogPanel.host(for: browser).attachedSheet == nil else { return }
        let session = EnginePageDialog(window, elements, dialog)
        open[ObjectIdentifier(window)] = session
        session.showAlert(over: browser)
    }

    private init(_ window: NSWindow, _ elements: [NSAccessibilityProtocol], _ dialog: EngineDialog) {
        self.window = window
        self.elements = elements
        self.dialog = dialog
    }

    private func show(over page: NSView) {
        guard let card = PageSheet(over: page, present: { [weak self] anchor, answer in self?.present(over: anchor, answer) },
                                   completion: { [weak self] response in self?.answered(response) }) else {
            Self.open[ObjectIdentifier(window)] = nil
            return
        }
        self.card = card
        watch()
    }

    private func showAlert(over browser: NSWindow) {
        let removes = dialog.removesExtension
        let alert = AppDialog(title: dialog.title, message: removes ? ExtensionRemoval.message(isShared: false, isPestoCopy: false, profileCount: 1) : dialog.message,
                              actions: [DialogAction(dialog.accept, role: removes ? .destructive : .primary)] + (dialog.cancel.map { [DialogAction($0, role: .cancel)] } ?? []),
                              suppressionTitle: dialog.tick, icon: .tile("puzzlepiece.extension", removes ? .red : .main))
        let ticked = dialog.tickIndex.map { (elements[$0].accessibilityValue() as? NSNumber)?.boolValue ?? false } ?? false
        alert.isSuppressed = ticked
        self.alert = alert
        watch()
        alert.present(over: browser) { [weak self] response in
            guard let self else { return }
            if response == .alertFirstButtonReturn, let tick = dialog.tickIndex, alert.isSuppressed != ticked { _ = elements[tick].accessibilityPerformPress() }
            answered(response)
        }
        panel = alert.window
    }

    private func watch() {
        hideChromiums(true)
        let center = NotificationCenter.default
        // Its page went away, or Chromium answered for itself.
        observers = [center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish() }
        }, center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
            // Chromium hands its dialog the keys as its tab comes back: the card is what the user types in.
            MainActor.assumeIsolated { if let panel = self?.panel, panel.isVisible { panel.makeKey() } }
        }]
    }

    /// Its content and shadow, not the window's own alpha: Chromium fades the window in behind AppKit's back.
    private func hideChromiums(_ hidden: Bool) {
        (window.contentView?.superview ?? window.contentView)?.alphaValue = hidden ? 0 : 1
        window.hasShadow = !hidden
        window.ignoresMouseEvents = hidden
    }

    private func present(over anchor: NSWindow, _ answer: @escaping (NSApplication.ModalResponse) -> Void) {
        let width = PageDialog.width(usual: DialogMetrics.width, pageWidth: anchor.frame.width)
        guard !dialog.fields.isEmpty else {
            let card = AppDialog(title: dialog.title, message: dialog.message,
                                 actions: PageDialog.actions(accept: dialog.accept, cancel: dialog.cancel).buttons, icon: .tile("arrow.clockwise", .main), width: width)
            card.present(over: anchor, completion: answer)
            panel = card.window
            return
        }
        var response = NSApplication.ModalResponse.abort
        // A saved login Chromium has filled in: the name shows, and the password is used as it is unless another is typed.
        let name = value(0), hasPassword = !value(1).isEmpty
        var close: (() -> Void)?
        let view = SignInDialog(dialog: dialog, width: width, name: name, hasPassword: hasPassword, onSignIn: { [weak self] name, password in
            self?.fill(0, name)
            if !password.isEmpty { self?.fill(1, password) }
            response = .alertFirstButtonReturn
            close?()
        }, onCancel: {
            response = .alertSecondButtonReturn
            close?()
        })
        let panel = DialogPanel(over: anchor, content: view)
        panel.title = dialog.title
        close = { [weak panel] in panel?.close() }
        panel.onDismiss = { answer(response) }
        self.panel = panel
        panel.show()
    }

    private func answered(_ response: NSApplication.ModalResponse) {
        guard Self.open[ObjectIdentifier(window)] === self else { return }
        let accepted = response == .alertFirstButtonReturn
        press(accepted ? dialog.acceptIndex : dialog.cancelIndex ?? dialog.acceptIndex, tries: 3)
    }

    /// Chromium ignores a press in the first moment its dialog shows, so one that did nothing is made again. If it still
    /// stands, it is shown: a page must not wait on a question nobody sees.
    private func press(_ index: Int, tries: Int) {
        guard window.isVisible, Self.open[ObjectIdentifier(window)] === self else { return finish() }
        guard tries > 0 else {
            hideChromiums(false)
            return finish()
        }
        _ = elements[index].accessibilityPerformPress()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in press(index, tries: tries - 1) }
    }

    private func finish() {
        guard Self.open.removeValue(forKey: ObjectIdentifier(window)) != nil else { return }
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        card?.close()
        card = nil
        alert?.close()
        alert = nil
        panel = nil
    }

    private func value(_ field: Int) -> String { elements[dialog.fieldIndices[field]].accessibilityValue() as? String ?? "" }
    private func fill(_ field: Int, _ text: String) { elements[dialog.fieldIndices[field]].setAccessibilityValue(text) }

    // MARK: Reading Chromium's dialog

    private static func elements(of window: NSWindow) -> [NSAccessibilityProtocol] {
        var found: [NSAccessibilityProtocol] = []
        func add(_ any: Any?, depth: Int) {
            guard depth < 40, let element = any as? NSAccessibilityProtocol else { return }
            found.append(element)
            for child in element.accessibilityChildren() ?? [] { add(child, depth: depth + 1) }
        }
        for child in window.contentView?.accessibilityChildren() ?? [] { add(child, depth: 0) }
        return found
    }

    private static func read(_ element: NSAccessibilityProtocol) -> EngineDialog.Element {
        let role = element.accessibilityRole()?.rawValue ?? "AXUnknown"
        let words = role == "AXStaticText" ? element.accessibilityValue() as? String : nil
        let text = [words, element.accessibilityTitle(), element.accessibilityLabel()].lazy.compactMap { $0 }.first { !$0.isEmpty }
        return EngineDialog.Element(role: role, subrole: element.accessibilitySubrole()?.rawValue, text: text ?? "")
    }

    /// The page Chromium put its dialog over: the one on screen under the dialog's top middle.
    private static func page(under window: NSWindow, in browser: NSWindow) -> NSView? {
        let point = browser.convertPoint(fromScreen: NSPoint(x: window.frame.midX, y: window.frame.maxY - 8))
        func find(_ view: NSView) -> NSView? {
            guard !view.isHidden else { return nil }
            for child in view.subviews.reversed() { if let found = find(child) { return found } }
            guard NSStringFromClass(type(of: view)) == "WebContentsViewCocoa" else { return nil }
            return view.convert(view.bounds, to: nil).contains(point) ? view : nil
        }
        return browser.contentView.flatMap(find)
    }
}

/// A website's name and password (HTTP authentication).
private struct SignInDialog: View {
    let dialog: EngineDialog
    let width: CGFloat
    let hasPassword: Bool
    let onSignIn: (String, String) -> Void
    let onCancel: () -> Void
    @State private var name: String
    @State private var password = ""

    init(dialog: EngineDialog, width: CGFloat, name: String, hasPassword: Bool, onSignIn: @escaping (String, String) -> Void, onCancel: @escaping () -> Void) {
        self.dialog = dialog
        self.width = width
        self.hasPassword = hasPassword
        self.onSignIn = onSignIn
        self.onCancel = onCancel
        _name = State(initialValue: name)
    }

    var body: some View {
        let room = width - 2 * DialogMetrics.inset
        DialogForm(title: dialog.title, message: dialog.message, symbol: "lock", action: dialog.accept, enabled: true, width: width,
                   onAction: signIn, onCancel: onCancel) {
            VStack(alignment: .leading, spacing: 14) {
                DialogLabeled(dialog.fields[0]) { DialogTextField(text: $name, placeholder: "", width: room, onSubmit: signIn) }
                DialogLabeled(dialog.fields[1]) {
                    DialogTextField(text: $password, placeholder: hasPassword ? "••••••••" : "", width: room, kind: .secure, opensFocused: false, onSubmit: signIn)
                }
            }
        }
    }

    private func signIn() { onSignIn(name, password) }
}
