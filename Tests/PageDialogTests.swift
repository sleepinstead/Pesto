// A page's alert, confirm, prompt and "Leave site?" draw as Pesto's own dialog, on the engine's real sheet view.
import AppKit

enum PestoLog { static func note(_ line: String) { print(line) } }

/// Chromium's owner of an app-wide alert, with the methods PageDialogs takes over.
@objc(AlertBridgeHelper)
@MainActor
final class AlertBridgeHelper: NSObject {
    @objc let alert = NSAlert()
    var answers: [Int] = []
    var drewItsOwn = false
    var onAnswer: (() -> Void)?
    @objc dynamic func showAlert() { drewItsOwn = true }
    @objc dynamic func closeWindow() {}
    @objc(alertDidEnd:returnCode:contextInfo:)
    dynamic func ended(_ alert: NSAlert, code: Int, context: UnsafeMutableRawPointer?) { answers.append(code); onAnswer?() }

    init(leaving: Bool) {
        super.init()
        alert.messageText = leaving ? "Leave site?" : "Reload site?"
        alert.informativeText = "Changes you made may not be saved."
        alert.addButton(withTitle: leaving ? "Leave" : "Reload")
        alert.addButton(withTitle: "Cancel")
        alert.showsSuppressionButton = true
    }
}

@main
@MainActor
enum PageDialogTests {
    static func require(_ condition: Bool, _ message: String) {
        guard !condition else { return }
        fputs("page dialogs: \(message)\n", stderr)
        exit(1)
    }

    static func wait(_ message: String, _ condition: () -> Bool) {
        let deadline = Date(timeIntervalSinceNow: 3)
        while !condition(), Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }
        require(condition(), message)
    }

    static func sheet(in window: NSWindow) -> DialogPanel? {
        window.childWindows?.lazy.compactMap { $0.attachedSheet as? DialogPanel }.first
    }

    static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        NSApp.finishLaunching()
        PageDialogs.install()
        let window = NSWindow(contentRect: NSRect(x: 40, y: 80, width: 800, height: 520), styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderBack(nil)
        let page = NSView(frame: window.contentView!.bounds)
        window.contentView!.addSubview(page)
        var answers: [NSApplication.ModalResponse] = []
        func ask(_ title: String, _ message: String, _ accept: String, _ cancel: String?, _ prompt: String? = nil) -> PestoPageDialogSheet {
            let view = PestoPageDialogSheet(title: title, message: message, accept: accept, cancel: cancel, prompt: prompt)
            view.showOverView(page) { answers.append($0) }
            wait("\(title) did not open as Pesto's dialog") { sheet(in: window)?.isVisible == true }
            return view
        }

        _ = ask("Leave site?", "Changes you made may not be saved.", "Leave", "Cancel")
        require(AppDialog.presented?.title == "Leave site?" && AppDialog.presented?.message == "Changes you made may not be saved.",
                "the page's words are not on the card")
        require(AppDialog.presented?.actions.buttons.map(\.title) == ["Leave", "Cancel"], "the page's buttons are not on the card")
        AppDialog.presented?.select(1)
        wait("Cancel did not answer the page") { answers == [.alertSecondButtonReturn] }
        require(sheet(in: window) == nil, "the dialog stayed after Cancel")

        let prompt = ask("example.test says", "Name?", "OK", "Cancel", "Ada")
        require(AppDialog.presented?.input == "Ada", "the prompt lost its default text")
        AppDialog.presented?.input = "Grace"
        AppDialog.presented?.select(0)
        wait("OK did not answer the prompt") { answers.count == 2 }
        require(answers.last == .alertFirstButtonReturn && prompt.userInput() == "Grace", "the page did not get what was typed")

        let hidden = ask("example.test says", "Hello", "OK", nil)
        page.isHidden = true
        wait("a hidden page left its dialog showing") { !NSApp.windows.contains { $0 is DialogPanel && $0.isVisible } }
        page.isHidden = false
        wait("the dialog did not come back with its page") { sheet(in: window)?.isVisible == true }
        hidden.close()
        wait("Chromium took its dialog down but the card stayed") { !NSApp.windows.contains { $0 is DialogPanel && $0.isVisible } }
        require(answers.count == 2, "a dialog Chromium took down answered the page")

        let returned = checkDim(of: page, in: window) { ask("example.test says", "Hello", "OK", "Cancel") }
        returned?.select(0)
        wait("a dialog that came back did not answer the page") { answers.count == 3 }
        require(answers.last == .alertFirstButtonReturn, "a dialog that came back gave the page another answer")
        wait("the window stayed dimmed after the answer") { !isDimmed(window) }

        checkChromiumsAlerts(over: window)

        _ = ask("example.test says", "Hello", "OK", nil)
        window.close()
        wait("closing the window did not answer the page") { answers.count == 4 }
        require(answers.last == .abort, "closing the window pressed OK")
        print("Page dialogs passed")
    }

    /// macOS's grey over all of `window` while a sheet is up on it or on a window over it.
    static func isDimmed(_ window: NSWindow) -> Bool {
        window.contentView?.superview?.subviews.contains { $0.className.contains("Dimming") && !$0.isHidden } == true
    }

    /// The dim goes with the page's dialog when another tab is selected, and comes back with it. The dialog, still up, is returned.
    // promise: bug-2304 bug-2318
    static func checkDim(of page: NSView, in window: NSWindow, ask: () -> PestoPageDialogSheet) -> AppDialog? {
        let view = ask()
        let dialog = AppDialog.presented
        wait("a page's dialog did not dim its window") { isDimmed(window) }
        page.isHidden = true
        wait("the window stayed dimmed after its page was hidden") { !isDimmed(window) }
        // Another dialog in the meantime has a dim of its own.
        let other = AppDialog(title: "Another dialog")
        other.present(over: window) { _ in }
        wait("another dialog did not dim the window") { isDimmed(window) }
        func colored(_ layer: CALayer?) -> Bool { layer.map { ($0.backgroundColor != nil && !$0.bounds.isEmpty) || ($0.sublayers ?? []).contains(where: colored) } ?? false }
        wait("the dim has no colour") { window.contentView?.superview?.subviews.contains { $0.className.contains("Dimming") && colored($0.layer) } == true }
        other.close()
        // It was gone from one frame to the next, a jump of light over the whole window. What shows of it fades (bug-2318).
        let fades = window.contentView?.superview?.layer?.sublayers?.contains { $0.animation(forKey: "dim") != nil && $0.zPosition > 0 && $0.sublayers?.isEmpty == false } == true
        require(fades || ReduceMotion.isOn, "the dim went without a fade")
        wait("the window stayed dimmed after another dialog") { window.attachedSheet == nil && !isDimmed(window) }
        page.isHidden = false
        wait("the dim did not come back with the page's dialog") { sheet(in: window)?.isVisible == true && isDimmed(window) }

        // A page dragged to another window takes its dialog along and leaves no dim behind.
        let second = NSWindow(contentRect: window.frame, styleMask: .titled, backing: .buffered, defer: false)
        second.isReleasedWhenClosed = false
        second.orderBack(nil)
        let home = page.superview
        second.contentView!.addSubview(page)
        wait("the dialog did not follow its page to another window") { sheet(in: second)?.isVisible == true }
        wait("the window a page left stayed dimmed") { !isDimmed(window) }
        home?.addSubview(page)
        wait("the dim did not come back to the page's first window") { sheet(in: window)?.isVisible == true && isDimmed(window) }
        second.close()
        require(view.window === window, "the page's dialog lost its page")
        return dialog
    }

    /// "Leave site?" and "Reload site?", which Chromium shows apart from the page.
    static func checkChromiumsAlerts(over window: NSWindow) {
        func card() -> DialogPanel? { window.attachedSheet as? DialogPanel }
        let leave = AlertBridgeHelper(leaving: true), reload = AlertBridgeHelper(leaving: false)
        // Quitting asks for each page in turn: the next question comes from inside the last one's answer.
        leave.onAnswer = { reload.showAlert() }
        leave.showAlert()
        wait("Leave site? did not open as Pesto's dialog") { card()?.isVisible == true }
        require(!leave.drewItsOwn && AppDialog.presented?.title == "Leave site?", "Leave site? kept the system's look")
        AppDialog.presented?.isSuppressed = true
        AppDialog.presented?.select(0)
        wait("Leave did not answer") { leave.answers == [NSApplication.ModalResponse.alertFirstButtonReturn.rawValue] }
        require(leave.alert.suppressionButton?.state == .on, "the tick was lost")
        wait("the next page's question did not open") { card()?.isVisible == true && AppDialog.presented?.title == "Reload site?" }
        require(!reload.drewItsOwn, "the next page's question kept the system's look")
        // Chromium takes it down (its page went away): nothing is answered.
        reload.closeWindow()
        wait("a withdrawn question stayed") { card() == nil }
        require(reload.answers.isEmpty, "a withdrawn question answered Chromium")

        let busy = AlertBridgeHelper(leaving: true)
        let other = AppDialog(title: "Another dialog")
        other.present(over: window) { _ in }
        busy.showAlert()
        require(busy.drewItsOwn && busy.answers.isEmpty, "a window with a dialog up lost the page's question")
        other.close()
        wait("the other dialog stayed") { window.attachedSheet == nil }
    }
}
