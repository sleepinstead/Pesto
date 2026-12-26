import AppKit
import SwiftUI

@main
enum DialogTests {
    private static var checks = 0

    @MainActor
    static func main() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        // The sheets take the app's appearance (bug-990): the checks below were measured on Arc's dark one, so they run
        // in Dark mode whatever the Mac (or CI's runner) is set to; checkLightSheet switches to Light itself.
        NSApp.appearance = NSAppearance(named: .darkAqua)
        // The card alone, as Reduce transparency draws it: a picture of a view has nothing behind it to show through.
        ReduceTransparency.shared.force(true)
        if let directory = ProcessInfo.processInfo.environment["PESTO_DIALOG_SNAPSHOTS"] { try snapshots(in: directory) }
        checkDeletion()
        checkButtons()
        checkButtonsFit()
        checkDisabledButton()
        checkFields()
        checkLightSheet()
        checkCorners()
        checkPanelDrawnInAnotherWindow()
        let parent = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 900, height: 700),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        parent.orderBack(nil)
        parent.resignKey()
        parent.resignMain()
        expect(NSApp.keyWindow == nil && NSApp.mainWindow == nil, "the background-window check has no key or main window")
        expect(AppDialog.parentWindow === parent, "an inactive app still anchors dialogs to its visible browser window")

        let acknowledgement = AppDialog(title: "You need at least one space.")
        acknowledgement.present(over: parent) { _ in }
        let acknowledgementWindow = sheet(over: parent)
        expect(acknowledgementWindow.isSheet && acknowledgementWindow.sheetParent === parent,
               "dialogs use the same native sheet presentation as the Space editor")
        guard let acknowledgementView = acknowledgementWindow.contentView else { fatalError("Dialog content missing") }
        expect(acknowledgementWindow.hasShadow && acknowledgementWindow.animationBehavior == .default,
               "AppKit owns the sheet's shadow")
        expect(abs(acknowledgementWindow.frame.midX - parent.frame.midX) <= 1 && abs(acknowledgementWindow.frame.midY - parent.frame.midY) <= 16,
               "a sheet stands in the middle, not at the window's top (\(acknowledgementWindow.frame) in \(parent.frame))")
        expect(acknowledgementView.bounds.width == DialogMetrics.width && acknowledgementView.bounds.height < 400,
               "the panel fits the card rather than covering the browser window")
        // Its parts are still on their way in.
        settle(DialogMotion.arrive.duration + DialogMotion.part(2).end + 0.1)
        let acknowledgementBitmap = bitmap(of: acknowledgementView)
        let face = acknowledgementBitmap.colorAt(x: 15, y: acknowledgementBitmap.pixelsHigh / 2)!.usingColorSpace(.sRGB)!
        let reference = AppDialog(title: "You need at least one space.").prepareWindow()
        let referenceBitmap = bitmap(of: reference.contentView!)
        let referenceFace = referenceBitmap.colorAt(x: 15, y: referenceBitmap.pixelsHigh / 2)!.usingColorSpace(.sRGB)!
        expect(abs(face.redComponent - referenceFace.redComponent) < 0.025 && abs(face.blueComponent - referenceFace.blueComponent) < 0.025,
               "the parent window's dim must not change the card's colors")
        reference.close()
        let buttonPoint = accentButtonCenter(in: acknowledgementBitmap, view: acknowledgementView)
        let hit = acknowledgementView.hitTest(buttonPoint)
        expect(hit != nil, "the sheet content receives pointer events")
        acknowledgementWindow.close()

        for code: UInt16 in [36, 53, 76] {
            let dialog = deletion()
            var responses: [NSApplication.ModalResponse] = []
            dialog.present(over: parent) { responses.append($0) }
            let window = sheet(over: parent)
            expect(window.sheetParent === parent, "a deletion is attached to its source window")
            expect(window.animationBehavior == .default, "a deletion is a plain sheet")
            expect(window.canBecomeKey, "the dialog can receive keyboard input")
            window.sendEvent(key(code, window: window))
            expect(window.isDismissing, "answering ends the native sheet session")
            expect(responses == [code == 53 ? .alertSecondButtonReturn : .alertFirstButtonReturn], "Return and Escape keep the original response indices")
            expect(parent.attachedSheet == nil, "answering detaches the sheet")
            window.close()
            expect(responses.count == 1, "a completion runs exactly once")
        }

        let rename = AppDialog(title: "Rename your Profile", actions: [DialogAction("Save"), .cancel], input: "", requiresInput: true)
        var renamed: NSApplication.ModalResponse?
        rename.present(over: parent) { renamed = $0 }
        let renameWindow = sheet(over: parent)
        let inputContainer = findInputContainer(in: renameWindow.contentView)
        expect(inputContainer != nil, "input dialogs host a native AppKit input field outside the scroll view")
        if let inputContainer {
            renameWindow.makeFirstResponder(inputContainer.field)
            expect(inputContainer.field.currentEditor() != nil, "focusing the input field opens its text editor for typing and paste")
            inputContainer.field.currentEditor()?.insertText("https://example.com/feed.xml")
            NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: inputContainer.field)
            expect(rename.input == "https://example.com/feed.xml", "typing or pasting into the field updates dialog.input")
            rename.input = ""
        }
        renameWindow.sendEvent(key(36, window: renameWindow))
        expect(renamed == nil && renameWindow.isVisible, "empty names cannot submit")
        rename.input = "Work"
        renameWindow.sendEvent(key(36, window: renameWindow))
        expect(renamed == .alertFirstButtonReturn && rename.input == "Work", "the edited text survives dismissal")

        let profile = AppDialog(title: "Change Profile", actions: [DialogAction("Change Profile"), .cancel], suppressionTitle: "Don’t ask again")
        var suppressed = false
        profile.present(over: parent) { _ in suppressed = profile.isSuppressed }
        profile.isSuppressed = true
        profile.select(0)
        expect(suppressed, "the suppression choice is available in the completion")

        checkShareWarning(over: parent)
        checkDownloadInADialog(over: parent)
        checkExtensionInstallSheet(over: parent)
        checkPasswordSaveSheet(over: parent)

        let confirmation = AppDialog(title: "Quit Pesto?", actions: [DialogAction("Quit"), .cancel])
        RunLoop.current.perform(inModes: [.modalPanel]) {
            MainActor.assumeIsolated {
                expect(sheet(over: parent).sheetParent === parent, "a synchronous confirmation also uses a native sheet")
                confirmation.select(1)
            }
        }
        expect(confirmation.runModal(over: parent) == .alertSecondButtonReturn, "a synchronous sheet returns Cancel after native dismissal")
        expect(parent.attachedSheet == nil, "the synchronous sheet leaves no attached modal behind")
        checkQuitKeyAgain(over: parent)

        let externallyDismissed = AppDialog(title: "Rename your Profile", actions: [DialogAction("Save"), .cancel], input: "Work")
        var externalResponse: NSApplication.ModalResponse?
        externallyDismissed.present(over: parent) { externalResponse = $0 }
        parent.endSheet(sheet(over: parent))
        expect(externalResponse == .abort, "native dismissal without a button cancels the operation")

        var dismissCustom: (() -> Void)?
        expect(DialogPanel.present(over: parent) { close in
            dismissCustom = close
            return Text("Profile settings").frame(width: 450, height: 338)
        }, "custom profile and URL views use the same sheet presenter")
        let customPanel = sheet(over: parent)
        expect(customPanel.contentView?.bounds.size == NSSize(width: 450, height: 338), "custom content keeps its measured size")
        expect(!DialogPanel.present(over: parent) { _ in Text("Duplicate") }, "custom content cannot replace an open sheet")
        dismissCustom?()
        expect(parent.attachedSheet == nil && !customPanel.isVisible, "closing custom content dismisses the native sheet")
        dismissCustom = nil

        let permission = AppDialog(title: "example.com wants to use your camera", actions: [DialogAction("Allow"), DialogAction("Block", role: .cancel)])
        var permissionResponse: NSApplication.ModalResponse?
        permission.present(over: parent) { permissionResponse = $0 }
        let permissionWindow = sheet(over: parent)
        var duplicateResponse: NSApplication.ModalResponse?
        AppDialog(title: "Another request").present(over: parent) { duplicateResponse = $0 }
        expect(duplicateResponse == .abort, "a duplicate request completes without replacing the first")
        expect(sheet(over: parent) === permissionWindow, "the original request stays visible")
        let permissionSize = permissionWindow.frame.size
        parent.setFrame(NSRect(x: -9900, y: -9900, width: 1100, height: 800), display: true)
        expect(permissionWindow.sheetParent === parent && permissionWindow.frame.size == permissionSize,
               "AppKit keeps the card attached without stretching it on parent resize")
        parent.close()
        expect(permissionResponse == .abort && !permissionWindow.isVisible, "closing the parent denies a pending permission")

        let modal = AppDialog(title: "Pesto is still open", actions: [DialogAction("Try Again"), DialogAction("Force Quit", role: .destructive), .cancel])
        let modalWindow = modal.prepareWindow()
        modalWindow.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        expect(modalWindow.contentView?.bounds.width == DialogMetrics.width && modalWindow.hasShadow,
               "a standalone panel fits its card and uses the system shadow")
        RunLoop.current.perform(inModes: [.modalPanel]) { MainActor.assumeIsolated { modal.select(1) } }
        expect(modal.runModal(over: nil) == .alertSecondButtonReturn, "a standalone modal returns its selected action")
        expect(!modalWindow.isVisible, "the standalone modal closes after a response")

        let autoClosing = AppDialog(title: "An older Pesto is still open")
        let autoClosingWindow = autoClosing.prepareWindow()
        autoClosingWindow.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        RunLoop.current.perform(inModes: [.modalPanel]) { NSApp.stopModal(withCode: .OK) }
        expect(autoClosing.runModal(over: nil) == .OK, "the old-copy timer can stop the modal without a button press")
        expect(!autoClosingWindow.isVisible, "external modal dismissal also removes the window")

        let error = AppDialog(error: NSError(domain: "DialogTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not save", NSLocalizedRecoverySuggestionErrorKey: "Try another folder."]))
        expect(error.title == "Could not save" && error.message == "Try another folder.", "errors keep their description and recovery advice")
        let errorWindow = error.prepareWindow()
        errorWindow.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        RunLoop.current.perform(inModes: [.modalPanel]) { MainActor.assumeIsolated { errorWindow.sendEvent(key(53, window: errorWindow)) } }
        expect(error.runModal(over: nil) == .alertFirstButtonReturn, "Escape acknowledges a one-button error")
        print("Dialogs: \(checks) checks passed")
    }

    /// A panel whose content is drawn in another window (the floating sidebar in the browser window) hangs a sheet asked
    /// from it on that window, and the sheet still counts as asked from the sidebar, which keeps it out under the dim
    /// (bug-1519). Asked over the window, it hung there as any sheet does and sent the sidebar away (bug-1841's rule).
    @MainActor
    private static func checkPanelDrawnInAnotherWindow() {
        let browser = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 900, height: 700),
                               styleMask: [.titled], backing: .buffered, defer: false)
        browser.isReleasedWhenClosed = false
        let panel = DrawnElsewherePanel(contentRect: NSRect(x: 0, y: 0, width: 260, height: 600), styleMask: [.borderless],
                                        backing: .buffered, defer: false)
        panel.drawnIn = browser
        expect(DialogPanel.host(for: panel) === browser, "a panel drawn in the browser window hands its sheets to that window")
        let sheet = DialogPanel(over: panel, content: Text("Delete?"))
        expect(sheet.askedFromSidebar, "a sheet asked from a panel drawn in the window counts as asked from the sidebar")
        let plain = DialogPanel(over: browser, content: Text("Quit?"))
        expect(!plain.askedFromSidebar, "a sheet asked over the window itself doesn't")
        panel.drawnIn = nil
        expect(DialogPanel.host(for: panel) === panel, "drawn in no other window, the panel keeps its own sheets")
    }

    @MainActor
    private static func deletion() -> AppDialog {
        AppDialog(title: "Delete your “Work” Space?", message: "This closes all the tabs and folders inside it.",
                  actions: [DialogAction("Delete", role: .destructive), .cancel])
    }

    /// A deletion: Cancel at the left and a red Delete at the right.
    @MainActor
    private static func checkDeletion() {
        let dialog = deletion()
        expect(dialog.actions.rows == [[1, 0]], "Cancel sits at the left, Delete at the right")
        expect(dialog.actions.key(at: 0) == "↩" && dialog.actions.key(at: 1) == "esc", "a deletion shows its keys")
        for code: UInt16 in [36, 53, 76] {
            let window = deletion().prepareWindow()
            window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
            expect(window.contentView?.bounds.width == DialogMetrics.width, "a deletion fits its card")
            expect(window.handleKey?(key(code, window: window)) == true, "a deletion handles Return, Escape and keypad Enter")
            expect(window.isDismissing, "a keyboard choice closes the dialog")
        }
        let window = deletion().prepareWindow()
        window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        guard let red = box(of: DialogPalette.dark.button(.red).rest.color, in: bitmap(of: window.contentView!)) else { fatalError("Delete isn't red") }
        expect(red.midX > DialogMetrics.width / 2, "the red button is at the right")
        window.close()
    }

    // promise: bug-876
    /// Two buttons share the card's width in halves, Cancel at the left, each with its key at its end: ↩ and esc, in the button's middle.
    @MainActor
    private static func checkButtons() {
        let window = AppDialog(title: "Quit Pesto?", actions: [DialogAction("Quit"), .cancel], picture: .delete).prepareWindow()
        window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        let image = bitmap(of: window.contentView!)
        let main = DialogPalette.dark.main, grey = DialogPalette.dark.button(.grey).rest.over(DialogPalette.dark.card)
        // The picture's tile is grey too, so both are looked for in the buttons' row.
        let row = NSRect(x: 0, y: image.size.height - DialogMetrics.inset - 48, width: DialogMetrics.width, height: 52)
        guard let cancel = box(of: grey, in: image, within: row),
              // Cancel's title is in the main button's colour too.
              let quit = box(of: main, in: image, within: NSRect(x: cancel.maxX, y: row.minY, width: row.maxX - cancel.maxX, height: row.height)) else { fatalError("Quit's and Cancel's buttons are missing") }
        expect(abs(quit.height - 44) <= 1 && abs(cancel.height - 44) <= 1 && abs(quit.width - cancel.width) <= 1 && abs(quit.midY - cancel.midY) <= 0.5, "both buttons are 44 pt tall, as wide as each other and on one line, not \(quit) and \(cancel)")
        expect(abs(cancel.minX - DialogMetrics.inset) <= 1 && abs(quit.maxX - (DialogMetrics.width - DialogMetrics.inset)) <= 1 && abs(quit.minX - cancel.maxX - DialogMetrics.rowGap) <= 1,
               "Cancel is at the card's left inset and Quit at its right, not \(cancel) and \(quit)")
        expect(abs(image.size.height - cancel.maxY - DialogMetrics.inset) <= 1, "as far from the card's bottom as from its sides")
        for (button, fill, key) in [(quit, main, "↩"), (cancel, grey, "esc")] {
            let end = NSRect(x: button.maxX - 44, y: button.minY + 6, width: 38, height: button.height - 12)
            guard let found = ink(on: fill, in: end, of: image) else { fatalError("The \(key) is missing") }
            expect(abs(found.midY - button.midY) <= 2.5 && abs(button.maxX - found.maxX - ButtonSize.dialog.padding) <= 3, "the \(key) is at its button's end, in its middle, not \(found) in \(button)")
        }
        window.close()
    }

    /// An update downloads in its dialog: the buttons make way for its progress, only Esc answers, and it can ask again after.
    @MainActor
    private static func checkDownloadInADialog(over parent: NSWindow) {
        let dialog = AppDialog(title: "Pesto 0.2.0 is available", actions: [DialogAction("Update"), DialogAction("Later", role: .cancel)], picture: .pesto)
        var answers: [NSApplication.ModalResponse] = [], pressed: [Int] = []
        dialog.staysOpen = { [unowned dialog] in
            pressed.append($0)
            guard $0 == 0 else { return false }
            dialog.progress = .init(title: "Downloading", percent: 0)
            return true
        }
        dialog.present(over: parent) { answers.append($0) }
        let window = sheet(over: parent)
        window.sendEvent(key(36, window: window))
        expect(pressed == [0] && answers.isEmpty && !window.isDismissing, "Update starts the download and the dialog stays")
        dialog.progress = .init(title: "Downloading", percent: 60)
        window.sendEvent(key(36, window: window))
        expect(pressed == [0], "Return presses nothing while it downloads")
        window.sendEvent(key(53, window: window))
        expect(answers == [.abort] && parent.attachedSheet == nil, "Esc takes it down")
    }

    /// Buttons too long for one row stay on the card: "Quit, and don't ask again" beside Cancel and Quit pushed all three,
    /// and the title, off its edges (22 Dec 2026).
    @MainActor
    private static func checkButtonsFit() {
        let long = AppDialog(title: "Quit Pesto?", actions: [DialogAction("Quit"), .cancel, DialogAction("Quit, and don’t ask again", role: .secondary)])
        for dialog in [long, .quit(tabs: 12), .shareLink(kind: "Split View")] {
            let window = dialog.prepareWindow()
            window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
            let image = bitmap(of: window.contentView!)
            window.close()
            let height = image.size.height
            for x in [2, DialogMetrics.width - DialogMetrics.inset + 1] {
                expect(ink(on: DialogPalette.dark.card, in: NSRect(x: x, y: 18, width: 5, height: height - 36), of: image) == nil,
                       "nothing of “\(dialog.title)” is drawn in the card's margins")
            }
        }
        expect(AppDialog.quit(tabs: 3).suppressionTitle == nil, "Warn before quitting is turned off in Settings only")
    }

    /// A form's button before it can be pressed still reads: `.plain` faded its title into the fill (Create Space, 22 Dec 2026).
    @MainActor
    private static func checkDisabledButton() {
        for dark in [true, false] {
            let palette = DialogPalette(dark: dark)
            let host = NSHostingView(rootView: DialogButton(title: "Create Space", enabled: false, kind: .main) {}
                .environment(\.dialogPalette, palette))
            let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -10000, y: -10000), size: host.fittingSize), styleMask: .borderless,
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            let image = bitmap(of: host)
            let ink = palette.offButton(.dialog).label
            expect(count(ink, in: image, within: 12) > 20, "a disabled button's title is drawn in its own ink (\(dark ? "dark" : "light"))")
            window.close()
        }
    }

    /// Lets what was put off to the main queue run.
    @MainActor
    private static func settle(_ time: Double = 0.05) {
        var done = false
        DispatchQueue.main.asyncAfter(deadline: .now() + time) { done = true }
        while !done { _ = NSApp.nextEvent(matching: .any, until: Date(timeIntervalSinceNow: 0.02), inMode: .default, dequeue: true) }
    }

    /// A form's fields: the first opens with the keys and a second waits, a secret isn't shown, a code can be filled in.
    @MainActor
    private static func checkFields() {
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 400, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let first = DialogInputContainer(placeholder: "Website")
        let second = DialogInputContainer(placeholder: "Name", opensFocused: false)
        second.frame.origin.y = 60
        window.contentView!.addSubview(second)
        window.contentView!.addSubview(first)
        window.orderBack(nil)
        settle()
        expect(first.field.currentEditor() != nil && second.field.currentEditor() == nil, "only the form's first field opens with the keys")
        var focused: [Bool] = []
        second.onFocus = { focused.append($0) }
        window.makeFirstResponder(second.field)
        settle()
        expect(focused.last == true, "the second field says so when it takes the keys")
        window.makeFirstResponder(first.field)
        settle()
        expect(focused.last == false, "and when it gives them up")
        window.close()
        expect(DialogInputContainer(placeholder: "", kind: .secure).field is NSSecureTextField, "a secret is typed as dots")
        expect(DialogInputContainer(placeholder: "", kind: .oneTimeCode).field.contentType == .oneTimeCode, "macOS can fill in a code")
        expect(!(first.field is NSSecureTextField), "plain text shows")
    }

    // promise: bug-990
    /// The sheet takes the app's appearance: a white card with dark words in Light mode, graphite with light ones in Dark.
    @MainActor
    private static func checkLightSheet() {
        for (name, palette) in [(NSAppearance.Name.aqua, DialogPalette.light), (.darkAqua, .dark)] {
            NSApp.appearance = NSAppearance(named: name)
            let window = AppDialog(title: "Delete this Space?", message: "This closes all the tabs and folders inside it.", actions: [DialogAction("Delete"), .cancel]).prepareWindow()
            window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
            let image = bitmap(of: window.contentView!)
            window.close()
            let enough = image.pixelsWide * image.pixelsHigh / 100
            expect(count(palette.card, in: image) > enough * 50, "\(name.rawValue): the card is \(palette.card)")
            expect(count(palette.main, in: image) > enough, "\(name.rawValue): the main button is ink")
            expect(count(palette.button(.grey).rest.over(palette.card), in: image) > enough, "\(name.rawValue): Cancel is grey")
            // The heading is hosted in a scroll view of its own, which drew it in the dark card's white on the white one.
            expect(count(palette.title, in: image, within: 24) > 100, "\(name.rawValue): the title is \(palette.title)")
            expect(count(palette.body, in: image, within: 24) > 60, "\(name.rawValue): the message is \(palette.body)")
            expect(count(DialogPalette(dark: !palette.isDark).card, in: image) < enough, "\(name.rawValue): nothing of the other card is left")
        }
        NSApp.appearance = NSAppearance(named: .darkAqua)
    }

    /// Whether two colours match to within `within` of 255 a channel, as raw components (the window draws in sRGB).
    private static func near(_ c: NSColor, _ rgb: RGB, _ within: CGFloat) -> Bool {
        abs(c.redComponent - rgb.r) * 255 < within && abs(c.greenComponent - rgb.g) * 255 < within && abs(c.blueComponent - rgb.b) * 255 < within
    }

    private static func count(_ rgb: RGB, in image: NSBitmapImageRep, within: CGFloat = 3) -> Int {
        var n = 0
        for y in 0..<image.pixelsHigh { for x in 0..<image.pixelsWide where image.colorAt(x: x, y: y).map({ near($0, rgb, within) }) == true { n += 1 } }
        return n
    }

    /// The box round a button of this fill, in points from the top left: the rows and columns with at least 10 pt of it.
    private static func box(of rgb: RGB, in image: NSBitmapImageRep, within area: NSRect? = nil) -> NSRect? {
        let scale = CGFloat(image.pixelsWide) / image.size.width, run = Int(10 * scale)
        var rows = [Int](repeating: 0, count: image.pixelsHigh), columns = [Int](repeating: 0, count: image.pixelsWide)
        let area = area ?? NSRect(origin: .zero, size: image.size)
        for y in Int(area.minY * scale)..<Int(area.maxY * scale) { for x in Int(area.minX * scale)..<Int(area.maxX * scale) where image.colorAt(x: x, y: y).map({ near($0, rgb, 3) }) == true { rows[y] += 1; columns[x] += 1 } }
        let ys = rows.indices.filter { rows[$0] >= run }, xs = columns.indices.filter { columns[$0] >= run }
        guard let y0 = ys.first, let y1 = ys.last, let x0 = xs.first, let x1 = xs.last else { return nil }
        return NSRect(x: CGFloat(x0) / scale, y: CGFloat(y0) / scale, width: CGFloat(x1 - x0 + 1) / scale, height: CGFloat(y1 - y0 + 1) / scale)
    }

    /// The box round what is drawn on `fill` inside `area`, in points from the top left.
    private static func ink(on fill: RGB, in area: NSRect, of image: NSBitmapImageRep) -> NSRect? {
        let scale = CGFloat(image.pixelsWide) / image.size.width
        var found: NSRect?
        for y in Int(area.minY * scale)..<Int(area.maxY * scale) { for x in Int(area.minX * scale)..<Int(area.maxX * scale) {
            guard let c = image.colorAt(x: x, y: y), !near(c, fill, 40) else { continue }
            let dot = NSRect(x: CGFloat(x) / scale, y: CGFloat(y) / scale, width: 1 / scale, height: 1 / scale)
            found = found?.union(dot) ?? dot
        } }
        return found
    }

    /// The box round everything of colour `rgb` inside `area`.
    private static func area(of rgb: RGB, in area: NSRect, of image: NSBitmapImageRep) -> NSRect? {
        let scale = CGFloat(image.pixelsWide) / image.size.width
        var found: NSRect?
        for y in Int(area.minY * scale)..<Int(area.maxY * scale) { for x in Int(area.minX * scale)..<Int(area.maxX * scale) {
            guard let c = image.colorAt(x: x, y: y), near(c, rgb, 4) else { continue }
            let dot = NSRect(x: CGFloat(x) / scale, y: CGFloat(y) / scale, width: 1 / scale, height: 1 / scale)
            found = found?.union(dot) ?? dot
        } }
        return found
    }

    // promise: bug-753
    /// The card rounds at 18 pt and nothing shows outside it: a titled sheet drew its own light corners there on macOS 14
    /// and 15.
    @MainActor
    private static func checkCorners() {
        for look in [NSAppearance.Name.darkAqua, .aqua] {
            NSApp.appearance = NSAppearance(named: look)
            let window = deletion().prepareWindow()
            window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
            expect(window.styleMask == .borderless && !window.isOpaque && window.backgroundColor == .clear, "the sheet has no frame of its own")
            let image = bitmap(of: window.contentView!)
            window.close()
            let scale = image.pixelsWide / Int(DialogMetrics.width), last = (image.pixelsWide - 1, image.pixelsHigh - 1)
            for (x, y) in [(0, 0), (last.0, 0), (0, last.1), (last.0, last.1), (2 * scale, 2 * scale)] {
                expect((image.colorAt(x: x, y: y)?.alphaComponent ?? 1) < 0.05, "\(look.rawValue): the corner at \(x), \(y) is clear")
            }
            expect((image.colorAt(x: 6 * scale, y: 6 * scale)?.alphaComponent ?? 0) > 0.95, "\(look.rawValue): inside the corner is the card")
        }
        NSApp.appearance = NSAppearance(named: .darkAqua)
    }

    // promise: bug-356
    /// Arc's share warning (Share Folder…, Share N Items…): Return copies the link, Escape doesn't, and the
    /// "Don’t show this again" choice reaches the completion.
    @MainActor
    private static func checkShareWarning(over parent: NSWindow) {
        for code: UInt16 in [36, 53] {
            let share = AppDialog.shareLink()
            var answer: (NSApplication.ModalResponse, Bool)?
            share.present(over: parent) { answer = ($0, share.isSuppressed) }
            let window = sheet(over: parent)
            expect(window.contentView?.bounds.size == window.contentView!.fittingSize && window.contentView!.bounds.width == DialogMetrics.width, "the share warning fits its card")
            share.isSuppressed = code == 36
            window.sendEvent(key(code, window: window))
            window.close()
            expect(answer?.0 == (code == 36 ? .alertFirstButtonReturn : .alertSecondButtonReturn) && answer?.1 == (code == 36),
                   "Return copies the share link and Escape cancels")
        }
    }

    // promise: bug-998
    /// Pesto's install sheet (Arc 1.176.0's dialog with Dia's "It can:" box): only a plain install is Pesto's to ask, Add
    /// Extension stays off for Chromium's half second (Return too), then answers yes; Cancel, Escape and the window
    /// closing answer no, each once. With permissions they are listed; without, one line says so.
    @MainActor
    private static func checkExtensionInstallSheet(over parent: NSWindow) {
        let clock = ManualScheduler()
        let prompts = ExtensionInstallPrompts(clock: clock)
        let lines: [ExtensionInstallAsk.Permission] = [.init("Read and change all your data on all websites"), .init("Display notifications"),
                                                       .init("Manage your downloads")]
        var answers: [Bool] = []
        expect(prompts.offer(ExtensionInstallAsk(kind: .reEnable, name: "Snake"), icon: nil, over: parent) { answers.append($0) } == nil
               && parent.attachedSheet == nil, "a prompt to turn an extension back on stays Chromium's")
        expect(prompts.offer(ExtensionInstallAsk(name: "Snake", extras: ["siteAccess"]), icon: nil, over: parent) { answers.append($0) } == nil
               && parent.attachedSheet == nil, "an install with a part the sheet doesn't draw stays Chromium's")
        expect(prompts.readout() == "none", "no sheet reads none")

        guard let snake = prompts.offer(ExtensionInstallAsk(name: "Snake"), icon: nil, over: parent, answer: { answers.append($0) }) else {
            fatalError("a plain install shows Pesto's sheet")
        }
        let window = sheet(over: parent)
        expect(snake.title == "Add “Snake” to Pesto?" && snake.message == "It needs no special permissions." && snake.list == nil,
               "with no permissions the sheet says so")
        expect(snake.actions.buttons.map(\.title) == ["Add", "Cancel"] && snake.actions.key(at: 0) == "↩" && snake.actions.key(at: 1) == "esc",
               "Add Extension takes Return and Cancel Escape")
        expect(prompts.readout().contains("message=It needs no special permissions. add=off"), "Add Extension starts off: \(prompts.readout())")
        expect(prompts.offer(ExtensionInstallAsk(name: "Claude"), icon: nil, over: parent) { answers.append($0) } == nil,
               "a second prompt while a sheet is up is left to Chromium")
        window.sendEvent(key(36, window: window))
        clock.advance(by: 0.49)
        window.sendEvent(key(36, window: window))
        expect(answers.isEmpty && !window.isDismissing, "Return does nothing before Chromium's half second is up")
        clock.advance(by: 0.01)
        expect(prompts.readout().contains("add=on"), "Add Extension comes on after half a second")
        window.sendEvent(key(36, window: window))
        expect(answers == [true] && parent.attachedSheet == nil && prompts.readout() == "none", "then Return adds the extension")

        _ = prompts.offer(ExtensionInstallAsk(name: "Snake"), icon: nil, over: parent) { answers.append($0) }
        let escaped = sheet(over: parent)
        escaped.sendEvent(key(53, window: escaped))
        expect(answers == [true, false], "Escape cancels at once, held or not")
        let cancelled = prompts.offer(ExtensionInstallAsk(name: "Snake"), icon: nil, over: parent) { answers.append($0) }
        cancelled?.select(1)
        expect(answers == [true, false, false], "Cancel answers no")

        let other = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 900, height: 700), styleMask: [.titled, .closable],
                             backing: .buffered, defer: false)
        other.isReleasedWhenClosed = false
        other.orderBack(nil)
        _ = prompts.offer(ExtensionInstallAsk(name: "Snake"), icon: nil, over: other) { answers.append($0) }
        other.close()
        expect(answers == [true, false, false, false], "closing the window under the sheet answers no, once")

        // Drawn: the box of permissions only when there are some.
        func pixels(_ dialog: AppDialog, _ rgb: RGB) -> Int {
            let window = dialog.prepareWindow()
            window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
            defer { window.close() }
            return count(rgb, in: bitmap(of: window.contentView!), within: 2)
        }
        func install(_ lines: [ExtensionInstallAsk.Permission]) -> AppDialog {
            ExtensionInstallPrompts.sheet(for: ExtensionInstallAsk(name: "Claude", permissions: lines), icon: nil)
        }
        let listed = install(lines).prepareWindow().frame.height, plain = install([]).prepareWindow().frame.height
        expect(listed > plain + 60, "three permissions take a line each: \(listed) pt tall against \(plain)")
        expect(pixels(install([]), DialogPalette.dark.main) > 1000, "Add Extension is the main button")
    }

    // promise: bug-1513
    /// The save-password sheet: "Save password for <host>?" and whose it is, then Save (Return) over Never on This Site and
    /// Not Now (Esc). Return saves, Escape is Not Now, Never on This Site blocks the site, and the window
    /// closing under it (or Chromium taking the prompt back) is no answer; each answers once. A window with a sheet up
    /// leaves the prompt to Chromium.
    @MainActor
    private static func checkPasswordSaveSheet(over parent: NSWindow) {
        let prompts = PasswordSavePrompts()
        var answers: [PasswordSavePrompt.Answer] = []
        expect(prompts.readout() == "none", "no sheet reads none")
        guard let dialog = prompts.offer(PasswordSavePrompt(host: "the-internet.herokuapp.com"), over: parent, answer: { answers.append($0) }) else {
            fatalError("a save prompt shows Pesto's sheet")
        }
        let window = sheet(over: parent)
        expect(dialog.title == "Save password for the-internet.herokuapp.com?" && dialog.message == PasswordSavePrompt.message
               && dialog.details.isEmpty, "without a username the sheet has only its words")
        expect(PasswordSavePrompts.sheet(for: PasswordSavePrompt(host: "a.test", username: "ada")).details.first?.value == "ada", "with one it says whose password it is")
        expect(prompts.readout().contains("buttons=Never on This Site|Not Now|Save"), "Never at the left, Save last: \(prompts.readout())")
        expect(dialog.actions.key(at: 0) == "↩" && dialog.actions.key(at: 1) == "esc", "Save takes Return and No Escape")
        expect(prompts.offer(PasswordSavePrompt(host: "b.test"), over: parent) { answers.append($0) } == nil,
               "a second prompt while a sheet is up is left to Chromium")
        window.sendEvent(key(36, window: window))
        expect(answers == [.save] && parent.attachedSheet == nil && prompts.readout() == "none", "Return saves")

        _ = prompts.offer(PasswordSavePrompt(host: "a.test"), over: parent) { answers.append($0) }
        let escaped = sheet(over: parent)
        escaped.sendEvent(key(53, window: escaped))
        expect(answers == [.save, .notNow], "Escape is No")
        prompts.offer(PasswordSavePrompt(host: "a.test"), over: parent) { answers.append($0) }?.select(2)
        expect(answers == [.save, .notNow, .never], "Never on this site blocks the site")
        prompts.offer(PasswordSavePrompt(host: "a.test"), over: parent) { answers.append($0) }?.close()
        expect(answers == [.save, .notNow, .never, .dismissed] && parent.attachedSheet == nil,
               "taken back by Chromium, the sheet goes with no answer")

        let other = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 900, height: 700), styleMask: [.titled, .closable],
                             backing: .buffered, defer: false)
        other.isReleasedWhenClosed = false
        other.orderBack(nil)
        _ = prompts.offer(PasswordSavePrompt(host: "a.test"), over: other) { answers.append($0) }
        other.close()
        expect(answers == [.save, .notNow, .never, .dismissed, .dismissed], "closing the window under the sheet is no answer, once")
    }

    @MainActor
    private static func snapshots(in directory: String) throws {
        let examples: [(String, AppDialog)] = [
            ("delete-space", AppDialog(title: "Delete your “Work main” Space?", message: "This closes all the tabs and folders inside it.",
                                       actions: [DialogAction("Delete Space", role: .destructive), .cancel], picture: .delete)),
            ("update", AppDialog(title: "Pesto 0.2.0 is available", actions: [DialogAction("Update"), DialogAction("Later", role: .cancel)],
                                 picture: .pesto, link: .init(title: "Release notes") {})),
            ("three-stacked", AppDialog(title: "Use the sidebar from your other Mac?", message: "Using it replaces this Mac’s sidebar, settings and shortcuts.",
                                        actions: [DialogAction("Use That Sidebar"), DialogAction("Replace It with This Mac’s", role: .secondary), .cancel], picture: .symbol("icloud"))),
            ("rename-profile", AppDialog(title: "Rename your Profile", message: "This won’t affect the names of any of the Spaces associated with this Profile.",
                                         actions: [DialogAction("Save"), .cancel], input: "Work", requiresInput: true, picture: .symbol("pencil"))),
            ("quit", .quit(tabs: 24)),
            ("stacked", AppDialog(title: "Quit Pesto?", actions: [DialogAction("Quit"), .cancel, DialogAction("Quit, and don’t ask again", role: .secondary)])),
            ("long-message", AppDialog(title: "Move these spaces to their Arc profiles?", message: Array(repeating: "Work → Work Profile", count: 80).joined(separator: "\n"),
                                       actions: [DialogAction("Move and Restart"), .cancel])),
            ("last-space", AppDialog(title: "This is your only space", message: "Make another space before you delete this one.")),
            ("share-link", .shareLink()),
            ("share-link-ticked", { let d = AppDialog.shareLink(); d.isSuppressed = true; return d }()),
            ("extension-install", ExtensionInstallPrompts.sheet(for: ExtensionInstallAsk(name: "Snake"), icon: nil)),
            ("extension-install-permissions", ExtensionInstallPrompts.sheet(for: ExtensionInstallAsk(name: "Claude", permissions: [
                .init("Access the page debugger backend"), .init("Read and change all your data on all websites"), .init("Display notifications"),
                .init("Manage your downloads")]), icon: nil)),
            ("password-save", PasswordSavePrompts.sheet(for: PasswordSavePrompt(host: "the-internet.herokuapp.com", username: "tomsmith")))
        ]
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, dialog) in examples {
            let window = dialog.prepareWindow()
            window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
            guard let view = window.contentView else { fatalError("Dialog content missing") }
            let bitmap = bitmap(of: view)
            guard let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Dialog PNG missing") }
            try png.write(to: folder.appendingPathComponent(name + ".png"))
            window.close()
        }
        let work = BrowserProfile(id: UUID(), name: "Work"), home = BrowserProfile(id: UUID(), name: "Home")
        let space = Space(id: UUID(), title: "Work", emoji: "", theme: SpaceColor.blue.theme, favoritesContainerID: UUID(), pinnedContainerID: UUID(), todayContainerID: UUID(),
                          createdAt: Date(timeIntervalSince1970: 0))
        for (look, appearance) in [("dark", NSAppearance.Name.darkAqua), ("light", .aqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            let forms: [(String, NSView)] = [
                ("create-space", NSHostingView(rootView: CreateSpaceDialog(draft: SpaceDraft(color: .pink), showIcons: { _, _, _, _ in }, onCreate: { _ in }, onCancel: {}))),
                ("change-profile", NSHostingView(rootView: ChangeProfileDialog(space: space, profiles: [work, home], onChange: { _ in }, onCreate: { _, _ in }, onCancel: {}))),
                ("add-website", NSHostingView(rootView: HomeSiteDialog(title: "Add a Website", message: "It shows on your home page.", action: "Add", name: "", url: "example.com",
                                                                       onSave: { _, _ in }, onCancel: {}))),
                ("edit-pinned", NSHostingView(rootView: EditPinnedURLDialog(url: "not an address", onSave: { _ in }, onCancel: {}))),
                ("delete-space", { let w = deletion().prepareWindow(); return w.contentView! }())
            ]
            for (name, host) in forms {
                host.setFrameSize(host.fittingSize)
                let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
                window.contentView = host
                window.orderFrontRegardless()
                RunLoop.main.run(until: Date().addingTimeInterval(0.1))
                try bitmap(of: host).representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent("\(name)-\(look).png"))
                window.close()
            }
        }
        NSApp.appearance = NSAppearance(named: .darkAqua)
    }

    @MainActor
    private static func bitmap(of view: NSView) -> NSBitmapImageRep {
        // Keep fixed RGB assertions independent of the monitor's ICC profile.
        view.window?.colorSpace = .sRGB
        view.layoutSubtreeIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fatalError("Dialog bitmap missing") }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap
    }

    @MainActor
    private static func accentButtonCenter(in bitmap: NSBitmapImageRep, view: NSView) -> NSPoint {
        let row = NSRect(x: 0, y: bitmap.size.height - 52, width: bitmap.size.width, height: 52)
        guard let button = [DialogPalette.dark.main, DialogPalette.dark.button(.grey).rest.over(DialogPalette.dark.card)].lazy.compactMap({ box(of: $0, in: bitmap, within: row) }).first else { fatalError("The acknowledgement has no button") }
        return NSPoint(x: button.midX, y: view.isFlipped ? button.midY : view.bounds.height - button.midY)
    }

    @MainActor
    private static func sheet(over parent: NSWindow) -> DialogPanel {
        guard let window = parent.attachedSheet as? DialogPanel else {
            fatalError("Native dialog sheet missing")
        }
        return window
    }

    /// ⌘Q again while "Quit Pesto?" runs modal answers Quit, as Arc's "Quit Arc?" takes it; the Quit menu item is off
    /// meanwhile, so the sheet reads the key. A held first ⌘Q's auto-repeats don't: the question stays for an answer.
    @MainActor
    private static func checkQuitKeyAgain(over parent: NSWindow) {
        func commandQ(_ window: NSWindow, repeat: Bool) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 1, windowNumber: window.windowNumber,
                             context: nil, characters: "q", charactersIgnoringModifiers: "q", isARepeat: `repeat`, keyCode: 12)!
        }
        let quit = AppDialog(title: "Quit Pesto?", actions: [DialogAction("Quit"), .cancel])
        quit.firstButtonKey = { $0.modifierFlags.contains(.command) && $0.charactersIgnoringModifiers == "q" }
        RunLoop.current.perform(inModes: [.modalPanel]) {
            MainActor.assumeIsolated {
                let window = sheet(over: parent)
                expect(window.handleKey?(commandQ(window, repeat: true)) == false && !window.isDismissing,
                       "a held ⌘Q's auto-repeat leaves Quit Pesto? open")
                expect(window.handleKey?(commandQ(window, repeat: false)) == true, "⌘Q again is the sheet's to answer")
            }
        }
        expect(quit.runModal(over: parent) == .alertFirstButtonReturn, "⌘Q again while Quit Pesto? runs modal answers Quit")
        expect(parent.attachedSheet == nil, "⌘Q's answer takes the sheet down")
    }

    @MainActor
    private static func key(_ code: UInt16, window: NSWindow) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 1, windowNumber: window.windowNumber,
                         context: nil, characters: code == 53 ? "\u{1b}" : "\r", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else { fatalError(message) }
        checks += 1
    }

    @MainActor
    private static func findInputContainer(in view: NSView?) -> DialogInputContainer? {
        guard let view else { return nil }
        if let container = view as? DialogInputContainer { return container }
        for subview in view.subviews {
            if let found = findInputContainer(in: subview) { return found }
        }
        return nil
    }
}

/// A panel drawn in another window, as the floating sidebar's is in the browser window (checkPanelDrawnInAnotherWindow).
private final class DrawnElsewherePanel: NSPanel, DialogHostingPanel {
    weak var drawnIn: NSWindow?
    var dialogHost: NSWindow? { drawnIn }
}

enum PestoLog { static func note(_ line: String) {} }
