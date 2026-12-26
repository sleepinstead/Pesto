import AppKit

/// Stand-in for the app's log (Services/PestoLog.swift), which the card writes to.
enum PestoLog { static func note(_ text: String) {} }

/// Pesto's own buttons over a page: Chrome's bars, the permission card and the page shown where one crashed.
@main
enum PageBarsTests {
    private static var checks = 0

    private static func expect(_ condition: Bool, _ what: String) {
        checks += 1
        guard condition else { print("FAIL: \(what)"); exit(1) }
    }

    @MainActor
    static func main() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        checkButtons()
        checkBars()
        checkPermissionCard()
        checkCrashedPage()
        if let directory = ProcessInfo.processInfo.environment["PESTO_DIALOG_SNAPSHOTS"] { try snapshots(in: directory) }
        print("Page bars and cards: \(checks) checks passed")
    }

    @MainActor private static func window(_ size: NSSize) -> NSWindow {
        let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: -10000, y: -10000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        return w
    }

    @MainActor private static func buttons(in view: NSView) -> [PressView] {
        view.subviews.flatMap { ($0 as? PressView).map { [$0] } ?? buttons(in: $0) }
    }

    @MainActor private static func names(_ list: [PressView]) -> [String] { list.map { $0.accessibilityLabel() ?? "" } }

    @MainActor private static func checkButtons() {
        var pressed = 0
        let plain = FlatButton("Reload", size: .large) { pressed += 1 }
        let keyed = FlatButton("Reload", key: "⌘R", size: .large) { pressed += 1 }
        expect(plain.frame.height == 40 && keyed.frame.height == 40, "a large button is 40 pt tall")
        expect(keyed.frame.width >= plain.frame.width + 7 + 18, "a key gets room of its own beside the title")
        expect(plain.accessibilityPerformPress() && pressed == 1, "a press runs the button")
        plain.isEnabled = false
        expect(!plain.accessibilityPerformPress() && pressed == 1, "a button that is off can't be pressed")
        let glyph = FlatButton("", symbol: "plus", label: "Larger Text", size: .medium) {}
        expect(glyph.frame.size == NSSize(width: 32, height: 32) && glyph.accessibilityLabel() == "Larger Text", "a symbol alone is square and has a name")
    }

    @MainActor private static func checkBars() {
        let strip = InfoBarStrip(frame: NSRect(x: 0, y: 0, width: 700, height: 200))
        var heard: [String] = []
        strip.onAction = { heard.append("\($0) \($1)") }
        strip.show([PageInfoBar(id: 1, message: "“Playwright” started debugging this browser", cancel: "Cancel"),
                    PageInfoBar(id: 2, message: "Sharing this tab to meet.example.com", ok: "Stop sharing", cancel: "Share this tab instead", link: "Learn more")])
        expect(strip.height == 106, "two bars take their cards and the room round them")
        strip.layoutSubtreeIfNeeded()
        let rows = strip.subviews
        expect(rows.count == 2 && rows[0].frame.maxY < rows[1].frame.minY && rows[1].frame.maxY <= strip.height, "bars stand one above the other")
        expect(names(buttons(in: rows[1])) == ["Learn more", "Stop sharing", "Share this tab instead", "Close"], "a bar has its link, buttons and ✕")
        for (b, answer) in zip(buttons(in: strip), ["1 cancel", "1 close", "2 link", "2 ok", "2 cancel", "2 close"]) {
            _ = b.accessibilityPerformPress()
            expect(heard.last == answer, "a bar's button says \(answer)")
        }
        for width in [320.0, 700, 1400] {
            strip.setFrameSize(NSSize(width: width, height: 200))
            strip.layoutSubtreeIfNeeded()
            let b = buttons(in: rows[0])
            expect(zip(b, b.dropFirst()).allSatisfy { $0.frame.maxX < $1.frame.minX } && b.last!.frame.maxX <= rows[0].bounds.maxX, "nothing overlaps at \(width) pt")
        }
    }

    @MainActor private static func checkPermissionCard() {
        func ask() -> PermissionPopover {
            PermissionPopover(title: "meet.example.com wants to use your camera and microphone", actions: [DialogAction("Allow"), DialogAction("Don’t Allow", role: .cancel)],
                              letter: "m", symbol: "camera.fill")
        }
        let w = window(NSSize(width: 900, height: 600)), page = w.contentView!
        w.orderBack(nil)
        for (name, answer) in [("Allow", NSApplication.ModalResponse.alertFirstButtonReturn), ("Don’t Allow", .alertSecondButtonReturn)] {
            var answers: [NSApplication.ModalResponse] = []
            var ended = 0
            let card = ask()
            card.onEnd = { ended += 1 }
            card.present(over: page) { answers.append($0) }
            let buttons = card.card!.buttons
            expect(names(buttons) == ["Don’t Allow", "Allow"], "the answer that changes nothing comes first")
            expect(!(card.card!.window!.canBecomeKey), "the page keeps the keys: Return in it can't allow anything")
            let at = card.card!.window!.frame
            expect(card.card!.convert(card.card!.bounds, to: nil).size == at.size && card.card!.frame.origin == .zero, "the card fills its panel (bug-2266)")
            expect(at.minX == w.frame.minX + 12 && at.maxY == w.frame.maxY - 12, "with no site controls it is in the page's top left corner")
            _ = buttons.first { $0.title == name }!.accessibilityPerformPress()
            expect(answers == [answer] && ended == 1, "\(name) answers once")
            expect(PermissionPopover.panels(over: w).isEmpty, "the card is gone after \(name)")
        }
        // Under the site controls, and never past the window's edge.
        var controls = NSRect(x: w.frame.minX + 400, y: w.frame.maxY - 60, width: 24, height: 24)
        var answers: [NSApplication.ModalResponse] = []
        let card = ask()
        card.present(over: page, under: { controls }) { answers.append($0) }
        var at = card.card!.window!.frame
        expect(at.midX == controls.midX && at.maxY == controls.minY - 8, "the card hangs centred under the site controls")
        controls.origin.x = w.frame.minX + 20
        w.setFrame(w.frame.insetBy(dx: 0, dy: 10), display: false)
        at = card.card!.window!.frame
        expect(at.minX == w.frame.minX + 12, "it follows them, inside the window")
        card.close()
        expect(answers == [.abort], "a card Pesto takes down answers nothing")
        w.close()
    }

    @MainActor private static func checkCrashedPage() {
        var reloads = 0
        let page = CrashedPageView(message: PageCrash.message(kind: "terminated", detail: "crashed")!) { reloads += 1 }
        for size in [NSSize(width: 1200, height: 800), NSSize(width: 300, height: 260)] {
            page.setFrameSize(size)
            page.layoutSubtreeIfNeeded()
            expect(page.subviews.allSatisfy { page.bounds.contains($0.frame) }, "everything fits a page of \(size)")
        }
        _ = buttons(in: page).first!.accessibilityPerformPress()
        expect(reloads == 1, "Reload reloads")
    }

    @MainActor private static func snapshots(in directory: String) throws {
        for (look, name) in [("dark", NSAppearance.Name.darkAqua), ("light", .aqua)] {
            let strip = InfoBarStrip(frame: NSRect(x: 0, y: 0, width: 760, height: 106))
            strip.show([PageInfoBar(id: 1, message: "“Playwright” started debugging this browser", cancel: "Cancel"),
                        PageInfoBar(id: 2, message: "Sharing this tab to meet.example.com", ok: "Stop sharing", link: "Learn more")])
            let crash = CrashedPageView(message: PageCrash.message(kind: "terminated", detail: "crashed")!) {}
            crash.setFrameSize(NSSize(width: 760, height: 420))
            let card = PermissionCardView(title: "meet.example.com wants to use your camera and microphone", letter: "m", symbol: "camera.fill",
                                          actions: [DialogAction("Allow"), DialogAction("Don’t Allow", role: .cancel)]) { _ in }
            for (file, view) in [("bars", strip), ("crash", crash), ("permission", card)] as [(String, NSView)] {
                let w = window(view.frame.size)
                w.appearance = NSAppearance(named: name)
                w.contentView = view
                view.layoutSubtreeIfNeeded()
                let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                view.cacheDisplay(in: view.bounds, to: bitmap)
                try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: directory).appendingPathComponent("\(file)-\(look).png"))
            }
        }
    }
}
