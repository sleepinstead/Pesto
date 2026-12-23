import AppKit
import Foundation

@main
enum PestoToastTests {
    @MainActor private static var checks = 0

    @MainActor
    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        restsAtTheBottomRightAndLeavesThePageItsClicks()
        aLongTextIsCutBeforeItsButtons()
        aTimedToastGoesAtOnceAsTheWindowLeavesFullScreen()
        theHintsButtonRunsItsAction()
        aToastThatStaysWaitsForItsAnswer()
        theWholeToastOpensItsTab()
        twoFingersDownSendATimedToastAway()
        aDragDownSendsATimedToastAwayAndPressesNothing()
        aToastShownWhileTheLastOneLeavesStays()
        voiceOverPressesItsButtons()
        if let dir = ProcessInfo.processInfo.environment["PESTO_TOAST_SNAPSHOTS"] { snapshots(dir) }
        print("Toast: \(checks) checks passed")
    }

    /// 20 pt in from the window's right and bottom edges. What draws (with the shadow round it) never takes the mouse; what
    /// takes the mouse is the toast's own frame.
    @MainActor
    private static func restsAtTheBottomRightAndLeavesThePageItsClicks() {
        let window = offscreenWindow(width: 1280)
        let toast = PestoToast()
        toast.show(.cannotAddPane, page: page(window), in: window)
        expect(toast.isShown && toast.message == .cannotAddPane, "the toast is up")
        expect(toast.frame.maxX == window.frame.maxX - 20 && toast.frame.minY == window.frame.minY + 20, "20 pt in from the bottom right (\(toast.frame))")
        expect(toast.frame.height == 44, "44 pt tall")
        let children = window.childWindows ?? []
        expect(children.count == 2, "one window draws, one takes the clicks")
        for child in children where child.frame != toast.frame {
            expect(child.ignoresMouseEvents, "the shadow's room lets the page's clicks through")
            expect(child.frame.minY == window.frame.minY && child.frame.maxX == window.frame.maxX, "it rises out of the window's own edge")
        }
        window.setFrame(NSRect(x: -10000, y: -10000, width: 900, height: 700), display: false)
        toast.follow(page: page(window), in: window)
        expect(toast.frame.maxX == window.frame.maxX - 20, "it keeps its corner as the window changes size")
        toast.dismiss()
        window.close()
    }

    /// Arc's own toast ran past a narrow window's left edge (bug-1129): Pesto's ends in "…" before its buttons.
    @MainActor
    private static func aLongTextIsCutBeforeItsButtons() {
        let text = "Still waiting for a-very-long-host-name-that-never-ends.example.com to respond"
        for width: CGFloat in [300, 640, 1280] {
            let window = offscreenWindow(width: width)
            let toast = PestoToast()
            toast.show(.init(text, .pesto), action: .init("Stop Loading"), page: page(window), in: window, onClose: {})
            let row = face(window).layoutNow
            expect(toast.frame.width <= 520 && toast.frame.minX >= window.frame.minX + 20, "in a \(width) pt window the toast stays inside (\(toast.frame))")
            expect(row.text.width < Draw.width(text, ToastFace.font), "in a \(width) pt window the text is cut")
            expect(row.buttons.count == 2 && row.text.maxX <= row.buttons[0].minX && row.buttons[1].maxX <= row.width, "in a \(width) pt window the buttons are whole")
            toast.dismiss()
            window.close()
        }
        let window = offscreenWindow(width: 1280)
        let toast = PestoToast()
        toast.show(.copiedURL, page: page(window), in: window)
        expect(face(window).layoutNow.text.width == Draw.width("Copied Current URL", ToastFace.font), "a short text is whole")
        toast.dismiss()
        window.close()
    }

    // promise: bug-1398
    /// "[esc] again to exit full screen" as the second Esc leaves full screen: it is off the window before macOS draws the
    /// way out, not still a child window there (a small dark square where the hint was, 10 Dec 2026). A toast that stays
    /// until its ✕ (onClose) stays, and one already on its way out goes too.
    @MainActor
    private static func aTimedToastGoesAtOnceAsTheWindowLeavesFullScreen() {
        let window = offscreenWindow(width: 1280)
        let toast = PestoToast()
        toast.show(.again("⎋", "again to exit full screen", .fullScreen), page: page(window), in: window)
        expect(toast.isShown, "the hint is up on its window")
        toast.windowWillLeaveFullScreen()
        expect(!toast.isShown, "the hint is gone as soon as the window starts out of full screen")
        expect(window.childWindows?.isEmpty ?? true, "no toast window is left a child of the window")
        toast.show(.copiedURL, page: page(window), in: window)
        toast.dismiss()
        toast.windowWillLeaveFullScreen()
        expect(window.childWindows?.isEmpty ?? true, "a toast on its way out goes at once too")
        let stays = PestoToast()
        stays.show(.init("Pesto 0.0.2 is available", .pesto), action: .init("Update"), page: page(window), in: window, onClose: {})
        stays.windowWillLeaveFullScreen()
        expect(stays.isShown, "a toast that stays until its ✕ stays")
        stays.dismiss()
        window.close()
    }

    // promise: bug-1512
    /// "[esc] again to exit full screen" with Edit Shortcut: a press runs its action and the toast goes.
    @MainActor
    private static func theHintsButtonRunsItsAction() {
        let window = offscreenWindow(width: 1280)
        var ran = 0
        let toast = PestoToast()
        toast.show(.again("⎋", "again to exit full screen", .fullScreen), action: .init("Edit Shortcut", run: { ran += 1 }), page: page(window), in: window)
        expect(toast.buttonTitles == ["Edit Shortcut"], "its button (\(toast.buttonTitles))")
        let row = face(window).layoutNow
        expect(row.text == .zero && row.cap.minX == 46 && row.after.minX > row.cap.maxX, "the key stands first, its words after it")
        click(window, at: row.buttons[0])
        expect(ran == 1 && !toast.isShown, "a click runs it and the toast goes")
        settle(window)
        window.close()
    }

    /// An update's toast: Update leaves it up (the update says what comes next), ✕ closes it and tells, and the pointer or
    /// the clock never takes it away.
    @MainActor
    private static func aToastThatStaysWaitsForItsAnswer() {
        let window = offscreenWindow(width: 1280)
        var ran = 0, closed = 0
        let toast = PestoToast()
        toast.show(.init("Pesto 0.0.2 is available", .pesto), action: .init("Update", kind: .hue(.green), run: { ran += 1 }), page: page(window), in: window, onClose: { closed += 1 })
        expect(toast.buttonTitles == ["Update", "Close"], "Update and ✕ (\(toast.buttonTitles))")
        click(window, at: face(window).layoutNow.buttons[0])
        expect(ran == 1 && toast.isShown, "Update runs and the toast stays")
        click(window, at: face(window).layoutNow.buttons[1])
        expect(closed == 1 && ran == 1 && !toast.isShown, "✕ closes it and tells")
        toast.show(.init("Pesto 0.0.2 is ready", .pesto), action: .init("Restart", answers: true, run: { ran += 1 }), page: page(window), in: window, onClose: { closed += 1 })
        click(window, at: face(window).layoutNow.buttons[0])
        expect(ran == 2 && closed == 1 && !toast.isShown, "a button that answers it takes it away")
        settle(window)
        window.close()
    }

    /// "New Tab Created" is a button (bug-543): a click anywhere on it opens the tab, and the toast goes.
    @MainActor
    private static func theWholeToastOpensItsTab() {
        let window = offscreenWindow(width: 1280)
        var opened = 0
        let toast = PestoToast()
        toast.show(.init("New Tab Created", .newTab), page: page(window), in: window, onTap: { opened += 1 })
        expect(toast.isTappable && face(window).layoutNow.chevron != .zero, "a chevron says it opens something")
        click(window, at: ToastLayout.tileFrame)
        expect(opened == 1 && !toast.isShown, "a click on its tile opens the tab")
        toast.show(.copiedURL, page: page(window), in: window)
        expect(!toast.isTappable && face(window).layoutNow.chevron == .zero, "the next toast doesn't open the tab")
        click(window, at: ToastLayout.tileFrame)
        expect(opened == 1 && toast.isShown, "a click on it does nothing")
        toast.dismiss()
        settle(window)
        window.close()
    }

    @MainActor
    private static func twoFingersDownSendATimedToastAway() {
        let window = offscreenWindow(width: 1280)
        func swipe(down: Bool) {
            let inverted = TestGesture.trackpadScroll(.began, at: .zero)?.isDirectionInvertedFromDevice ?? true
            let dy: Double = down == inverted ? 12 : -12
            for phase in [TestGesture.TrackpadPhase.began, .changed, .changed, .ended] {
                guard let e = TestGesture.trackpadScroll(phase, dy: phase == .changed ? dy : 0, at: .zero) else { fatalError("no scroll event") }
                touch(window)?.scrollWheel(with: e)
            }
        }
        let toast = PestoToast()
        toast.show(.copiedURL, action: .share("https://example.com"), page: page(window), in: window)
        swipe(down: false)
        expect(toast.isShown, "two fingers up leave the toast up")
        swipe(down: true)
        expect(!toast.isShown, "two fingers down send it away")
        settle(window)
        expect(window.childWindows?.isEmpty ?? true, "and off the window")
        let stays = PestoToast()
        stays.show(.init("Pesto 0.0.2 is available", .pesto), page: page(window), in: window, onClose: {})
        swipe(down: true)
        expect(stays.isShown, "a toast that stays until its ✕ stays")
        stays.dismiss()
        settle(window)
        window.close()
    }

    /// Dragged down from its button, the toast goes and the button isn't pressed; a press that barely moves still presses it.
    @MainActor
    private static func aDragDownSendsATimedToastAwayAndPressesNothing() {
        let window = offscreenWindow(width: 1280)
        var ran = 0
        func drag(down: CGFloat) -> PestoToast {
            let toast = PestoToast()
            toast.show(.screenshotCopied, action: .init("Save", run: { ran += 1 }), page: page(window), in: window)
            guard let view = touch(window) else { fatalError("no toast") }
            let button = face(window).layoutNow.buttons[0]
            view.mouseDown(with: event(.leftMouseDown, view, button.midX, button.midY))
            view.mouseDragged(with: event(.leftMouseDragged, view, button.midX, button.midY + down / 2))
            view.mouseDragged(with: event(.leftMouseDragged, view, button.midX, button.midY + down))
            // Let go back over the button, still leaving: the press must not count.
            view.mouseUp(with: event(.leftMouseUp, view, button.midX, button.midY))
            return toast
        }
        let away = drag(down: 20)
        expect(!away.isShown && ran == 0, "a drag down sends the toast away and presses nothing")
        settle(window)
        let pressed = drag(down: 2)
        expect(ran == 1 && !pressed.isShown, "a press that moves 2 pt still presses Save")
        settle(window)
        window.close()
    }

    /// The last toast's way out doesn't take the new one with it.
    @MainActor
    private static func aToastShownWhileTheLastOneLeavesStays() {
        let window = offscreenWindow(width: 1280)
        let toast = PestoToast()
        toast.show(.copiedURL, page: page(window), in: window)
        toast.dismiss()
        toast.show(.init("110%", .zoom), page: page(window), in: window)
        settle(window, empty: false)
        expect(toast.isShown && window.childWindows?.count == 2, "the new toast is still up")
        toast.dismiss(saying: "125%")
        expect(toast.isShown, "a message it no longer says doesn't take it away")
        toast.dismiss(saying: "110%")
        expect(!toast.isShown, "its own does")
        settle(window)
        window.close()
    }

    @MainActor
    private static func voiceOverPressesItsButtons() {
        let window = offscreenWindow(width: 1280)
        var ran = 0
        let toast = PestoToast()
        toast.show(.screenshotCopied, action: .init("Save", run: { ran += 1 }), page: page(window), in: window)
        guard let view = touch(window), let button = view.accessibilityChildren()?.first as? NSAccessibilityElement else { return expect(false, "VoiceOver finds the button") }
        expect(view.accessibilityLabel() == "Screenshot Copied to Clipboard", "VoiceOver reads the words")
        expect(button.accessibilityLabel() == "Save" && button.accessibilityPerformPress() && ran == 1, "and presses Save")
        settle(window)
        window.close()
    }

    /// Each kind, as the design's board shows them.
    @MainActor
    private static func snapshots(_ dir: String) {
        let kinds: [(String, ToastMessage, [ButtonFace], Bool)] = [
            ("link", .copiedURL, [ButtonFace(symbol: "square.and.arrow.up")], false), ("screenshot", .screenshotCopied, [ButtonFace(title: "Save")], false),
            ("pin", .init("Pinned Tab to Work", .pin), [], false), ("pause", .init("Paused 2 Tabs, 1 Kept Playing", .pause), [ButtonFace(title: "Show")], false),
            ("page", .pageNotSaved, [], false), ("pane", .cannotAddPane, [], false), ("tab", .init("New Tab Created in Work", .newTab), [], true),
            ("restored", .init("Tab restored to Work", .restored), [], true), ("archive", .init("Auto archived 3 tabs", .archive), [], true),
            ("update", .init("Pesto 0.0.2 is available", .pesto), [ButtonFace(title: "Update", kind: .hue(.green)), ButtonFace(symbol: "xmark", kind: .quiet)], false),
            ("code", .verificationCode, [ButtonFace(title: "AutoFill", kind: .hue(.blue))], false),
            ("escape", .again("⎋", "again to exit full screen", .fullScreen), [ButtonFace(title: "Edit Shortcut")], false),
            ("sidebar", .sidebarKey("⌘S"), [], false), ("zoom", .init("110%", .zoom), [], false),
        ]
        for dark in [true, false] {
            for (name, message, buttons, opens) in kinds {
                let face = ToastFace()
                face.message = message
                face.buttons = buttons
                face.opens = opens
                face.palette = DialogPalette(dark: dark)
                face.frame = NSRect(x: 0, y: 0, width: face.layoutNow.width, height: ToastLayout.height)
                guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(face.frame.width * 2), pixelsHigh: 88, bitsPerSample: 8, samplesPerPixel: 4,
                                                 hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
                rep.size = face.frame.size
                face.cacheDisplay(in: face.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/toast-\(name)-\(dark ? "dark" : "light").png"))
            }
        }
    }

    // MARK: Helpers

    @MainActor
    private static func offscreenWindow(width: CGFloat) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: width, height: 420), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    @MainActor private static func page(_ window: NSWindow) -> NSRect { NSRect(origin: .zero, size: window.frame.size) }

    @MainActor private static func touch(_ window: NSWindow) -> ToastTouch? {
        window.childWindows?.compactMap { $0.contentView as? ToastTouch }.last
    }

    @MainActor private static func face(_ window: NSWindow) -> ToastFace {
        func find(_ view: NSView) -> ToastFace? { view as? ToastFace ?? view.subviews.lazy.compactMap(find).first }
        guard let face = window.childWindows?.compactMap({ $0.contentView.flatMap(find) }).last else { fatalError("no toast on the window") }
        return face
    }

    @MainActor private static func event(_ type: NSEvent.EventType, _ view: NSView, _ x: CGFloat, _ y: CGFloat) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: view.convert(NSPoint(x: x, y: y), to: nil), modifierFlags: [], timestamp: 0,
                           windowNumber: view.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    @MainActor private static func click(_ window: NSWindow, at rect: NSRect) {
        guard let view = touch(window) else { fatalError("no toast to click") }
        view.mouseDown(with: event(.leftMouseDown, view, rect.midX, rect.midY))
        view.mouseUp(with: event(.leftMouseUp, view, rect.midX, rect.midY))
    }

    /// Runs until the toasts that leave are off the window, a second at most.
    @MainActor private static func settle(_ window: NSWindow, empty: Bool = true) {
        let end = Date().addingTimeInterval(empty ? 1 : PestoToast.leave + 0.2)
        while Date() < end, !(empty && window.childWindows?.isEmpty ?? true) { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
    }

    @MainActor
    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else { fatalError(message) }
        checks += 1
    }
}

/// TestGesture's log line, which the toast never reaches here.
enum PestoLog {
    static func note(_ message: String) {}
}
