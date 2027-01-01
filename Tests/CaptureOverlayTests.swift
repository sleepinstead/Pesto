import AppKit
import HashEngine

@main
enum CaptureOverlayTests {
    private static var checks = 0
    private static var failures = 0

    @MainActor
    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        CaptureSound.enabled = false
        for childHosted in [false, true] {
            checkPeekCapture(childHosted: childHosted)
        }
        checkEscape()
        checkCapturedPixels()
        checkLateScreenshots()
        checkCancelledScreenshot()
        checkCancelledImageLookup()
        checkFailureRecovery()
        checkMainWindow()
        checkLittleWindow()
        checkOptionPicksDeeper()
        checkTheFrameStandsOut()
        checkSurfaceFollowsTheAppearance()
        checkStickers()
        checkStepsBack()
        checkFullPage()
        checkFullPageGivesUp()
        checkWholePagePixels()
        checkZoomedAndLongPages()
        checkOtherKeyboards()
        checkEscapeInADrag()
        checkSecondClick()
        checkFocusedSticker()
        checkFarewell()
        checkEditRow()
        checkEditAgain()
        checkPixelsAreReadyToDraw()
        print("Capture overlay: \(checks) checks, \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }

    @MainActor
    private static func checkPeekCapture(childHosted: Bool) {
        let fixture = Fixture(childHosted: childHosted)
        defer { fixture.close() }
        pressCapture(fixture)
        fixture.answerScreenshots()
        let panel = fixture.peekPanel()
        expect(panel.parent === fixture.peekWindow, "capture belongs to Peek")
        expect(fixture.mainWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
               "capture must not cover the main page behind Peek")
        expect(panel.frame == fixture.pageRect, "capture covers Peek's actual page viewport")
        expect(panel.contentView?.bounds.size == fixture.pageRect.size, "the capture view matches Peek's viewport")
        expect(panel.isVisible && fixture.peekWindow.isVisible, "Peek stays visible while capture is open")
        guard let contents = panel.contentView?.layer?.sublayers?.first?.contents,
              CFGetTypeID(contents as CFTypeRef) == CGImage.typeID else {
            fatalError("The capture's page image is missing")
        }
        expectRed(contents as! CGImage)

        let event = captureKey(in: panel)
        expect(panel.contentView?.performKeyEquivalent(with: event) == false, "the capture shortcut reaches the command handler")
        pressCapture(fixture)
        expect(panel.parent == nil && !panel.isVisible, "the second capture command detaches and hides its panel")
        expect(fixture.peekWindow.isVisible, "ending capture keeps Peek visible")
    }

    @MainActor
    private static func checkEscape() {
        let fixture = Fixture()
        defer { fixture.close() }
        pressCapture(fixture)
        fixture.answerScreenshots()
        let panel = fixture.peekPanel()
        panel.contentView?.keyDown(with: key("\u{1b}", code: 53, in: panel))
        expect(panel.parent == nil && !panel.isVisible, "Escape dismisses the real capture panel")
        expect(fixture.peekWindow.isVisible, "Escape from capture keeps Peek open")
    }

    @MainActor
    private static func checkCapturedPixels() {
        let fixture = Fixture()
        defer { fixture.close() }
        var captured: Data?
        fixture.main.onCaptureFinished = { action, png in
            if action == .copy { captured = png }
        }
        pressCapture(fixture)
        fixture.answerScreenshots()
        let panel = fixture.peekPanel()
        let view = panel.contentView!
        let start = NSPoint(x: 30, y: 30), end = NSPoint(x: 190, y: 150)
        for (type, point) in [(NSEvent.EventType.leftMouseDown, start), (.leftMouseDragged, end), (.leftMouseUp, end)] {
            let event = NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: [],
                                          timestamp: 1, windowNumber: panel.windowNumber, context: nil,
                                          eventNumber: 0, clickCount: 1, pressure: 0)!
            switch type {
            case .leftMouseDown: view.mouseDown(with: event)
            case .leftMouseDragged: view.mouseDragged(with: event)
            default: view.mouseUp(with: event)
            }
        }
        let copy = key("c", code: 8, modifiers: .command, in: panel)
        expect(view.performKeyEquivalent(with: copy), "Command-C copies the selected capture")
        guard let captured, let image = NSBitmapImageRep(data: captured)?.cgImage else {
            fatalError("Copy did not produce a PNG")
        }
        expectRed(image)
        let expected = ContentCapture.pixelRect(for: NSRect(x: 30, y: 30, width: 160, height: 120),
                                               pageSize: view.bounds.size, imageSize: NSSize(width: 640, height: 480))
        expect(image.width == Int(expected.width) && image.height == Int(expected.height), "the PNG is cropped to the selected page area")
        expect(panel.parent == nil && !panel.isVisible && fixture.peekWindow.isVisible,
               "copy ends capture and leaves Peek open")
    }

    /// What is being taken stands out on any page, a dark one too (bug-850): a white line round it, dark hairlines on both
    /// sides of that for a white page, and the rest grey at about half its light.
    // promise: bug-850
    @MainActor
    private static func checkTheFrameStandsOut() {
        let line = CaptureStyle.frame.usingColorSpace(.sRGB)!
        expect([line.redComponent, line.greenComponent, line.blueComponent, line.alphaComponent] == [1, 1, 1, 1], "the frame is white")
        expect(CaptureStyle.hairline.usingColorSpace(.sRGB)!.brightnessComponent == 0 && CaptureStyle.hairline.alphaComponent >= 0.25,
               "a dark hairline keeps it off a white page")
        expect(CaptureStyle.dim == 0.52, "the page around it is about half as light")
    }

    /// The page's pixels come back from Page.captureScreenshot as the overlay draws them, made off the main thread:
    /// in Core Animation's own layout (32-bit BGRX, so a layer's first commit doesn't convert them on the main thread)
    /// with the page's colours unchanged, and the grey copy as dark as CaptureStyle says. Decoding and greying a page there stalled
    /// every capture 45–110 ms, and the RGBX image cost the first commit another 14–37 ms (the easel test's budget).
    @MainActor
    private static func checkPixelsAreReadyToDraw() {
        let colours: [(r: UInt8, g: UInt8, b: UInt8, grey: UInt8)] = [(243, 241, 235, 125), (212, 73, 76, 60), (79, 155, 143, 68)]
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let page = CGContext(data: nil, width: colours.count, height: 1, bitsPerComponent: 8, bytesPerRow: colours.count * 4,
                             space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let bytes = page.data!.assumingMemoryBound(to: UInt8.self)
        for (i, c) in colours.enumerated() { (bytes[i * 4], bytes[i * 4 + 1], bytes[i * 4 + 2], bytes[i * 4 + 3]) = (c.r, c.g, c.b, 255) }
        let png = CaptureView.png(page.makeImage()!)!
        guard let pixels = CapturePixels.make("{\"data\":\"\(png.base64EncodedString())\"}") else {
            expect(false, "a screenshot reply gives the page's pixels")
            return
        }
        let info = pixels.image.bitmapInfo
        expect(pixels.image.alphaInfo == .noneSkipFirst && info.contains(.byteOrder32Little) && pixels.image.bitsPerPixel == 32,
               "the page's pixels are in Core Animation's BGRX layout (alpha \(pixels.image.alphaInfo.rawValue), info \(info.rawValue))")
        func bgr(_ image: CGImage?, _ i: Int) -> [UInt8] {
            guard let image, let data = image.dataProvider?.data, let p = CFDataGetBytePtr(data) else { return [] }
            return [p[i * 4 + 2], p[i * 4 + 1], p[i * 4]]
        }
        for (i, c) in colours.enumerated() {
            expect(bgr(pixels.image, i) == [c.r, c.g, c.b], "pixel \(i) keeps the page's colour: \(bgr(pixels.image, i))")
            expect(bgr(pixels.grey, i) == [c.grey, c.grey, c.grey], "pixel \(i) greys to \(c.grey): \(bgr(pixels.grey, i))")
        }
        expect(pixels.grey?.bitmapInfo.contains(.byteOrder32Little) == true, "the grey copy is in Core Animation's layout too")
        expect(CapturePixels.make(nil) == nil && CapturePixels.make("{}") == nil, "a reply without a picture gives none")
    }

    /// bug-822: what holds the buttons is light with dark words in Light mode, and dark with light ones in Dark.
    // promise: bug-822
    @MainActor
    private static func checkSurfaceFollowsTheAppearance() {
        for (name, dark) in [(NSAppearance.Name.aqua, false), (.darkAqua, true)] {
            let surface = CaptureSurface()
            surface.appearance = NSAppearance(named: name)
            _ = surface.hold(.done, in: 900, rows: CaptureBar.buttons(asks: false))
            let palette = DialogPalette.of(surface.buttons[0].view.effectiveAppearance)
            expect(palette.isDark == dark && (RGBLight(palette.title) > 0.5) == dark && (RGBLight(palette.card) < 0.5) == dark,
                   "\(name.rawValue): the buttons read on what holds them")
        }
    }
    private static func RGBLight(_ c: RGB) -> Double { (c.r + c.g + c.b) / 3 }

    @MainActor
    private static func openCapture(_ fixture: Fixture) -> (panel: NSWindow, view: CaptureView, overlay: CaptureOverlay) {
        fixture.main.capturePage()
        fixture.answerScreenshots()
        guard let overlay = fixture.main.captureOverlay, let panel = fixture.mainWindow.childWindows?.first(where: { $0 is CapturePanel }),
              let view = panel.contentView as? CaptureView else { fatalError("The main window's capture panel is missing") }
        return (panel, view, overlay)
    }

    @MainActor
    private static func drag(_ view: NSView, from start: NSPoint, to end: NSPoint) {
        for (type, point) in [(NSEvent.EventType.leftMouseDown, start), (.leftMouseDragged, end), (.leftMouseUp, end)] {
            let event = NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 1,
                                          windowNumber: view.window!.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 0)!
            switch type {
            case .leftMouseDown: view.mouseDown(with: event)
            case .leftMouseDragged: view.mouseDragged(with: event)
            default: view.mouseUp(with: event)
            }
        }
    }

    /// Capture opens on three stickers; each takes what it says, from its key or a press, and the arrows go round them.
    // promise: bug-2331
    @MainActor
    private static func checkStickers() {
        let fixture = Fixture()
        defer { fixture.close() }
        var captured: Data?
        fixture.main.onCaptureFinished = { captured = $0 == .copy ? $1 : nil }
        let (panel, view, overlay) = openCapture(fixture)
        expect(view.surface.face == .pick && view.surface.stickers.map(\.mode) == CaptureMode.allCases, "Capture opens on its three stickers")
        view.keyDown(with: key("\u{F703}", code: 124, in: panel))
        expect(view.surface.stickers.map(\.picked) == [true, false, false], "the right arrow lights the first")
        view.keyDown(with: key("\u{F702}", code: 123, in: panel))
        expect(view.surface.stickers.map(\.picked) == [false, false, true], "and goes round")
        view.surface.stickers[1].press()
        expect(view.surface.face == .done && overlay.takenRect == view.bounds, "Visible Page takes the page as it shows")
        expect(view.surface.buttons.map(\.action) == [.copy, .save, .message, .edit, .retake], "then come the picture's buttons")
        view.keyDown(with: key("\r", code: 36, in: panel))
        expect(!overlay.isOpen && captured.flatMap { NSBitmapImageRep(data: $0) }.map { [$0.pixelsWide, $0.pixelsHigh] } == [640, 480],
               "Return copies all of it")
    }

    /// Every step has a way back: Escape from an area to the stickers, from a picture to where it came from, and out.
    // promise: bug-2332
    @MainActor
    private static func checkStepsBack() {
        let fixture = Fixture()
        defer { fixture.close() }
        let (panel, view, overlay) = openCapture(fixture)
        func press(_ chars: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) { view.keyDown(with: key(chars, code: code, modifiers: flags, in: panel)) }
        press("1", 18)
        expect(view.surface.face == .hint, "Selected Area says what to do")
        drag(view, from: NSPoint(x: 100, y: 100), to: NSPoint(x: 300, y: 260))
        expect(view.surface.face == .done && overlay.takenRect == NSRect(x: 100, y: 100, width: 200, height: 160), "a drag takes the area")
        press("\u{1b}", 53)
        expect(overlay.isOpen && view.surface.face == .hint && overlay.takenRect == nil, "Escape puts the picture back, to take another area")
        drag(view, from: NSPoint(x: 200, y: 200), to: NSPoint(x: 202, y: 260))
        expect(view.surface.face == .hint, "one too thin to be meant takes nothing")
        press("\u{1b}", 53)
        expect(view.surface.face == .pick, "then the stickers are back")
        press("2", 19)
        expect(view.performKeyEquivalent(with: key("r", code: 15, modifiers: .command, in: panel)) && view.surface.face == .pick,
               "Retake goes back to the stickers after a whole page")
        press("2", 19)
        spin { view.stage.isWhole && !view.stage.hanging.contains(CGPoint(x: 6, y: 300)) }
        drag(view, from: NSPoint(x: 6, y: 300), to: NSPoint(x: 66, y: 420))
        expect(view.surface.face == .done && overlay.takenRect == NSRect(x: 6, y: 300, width: 60, height: 120), "a drag beside the picture takes a new one")
        _ = overlay.debugMenu(run: "Retake")
        spin { view.surface.face == .hint }
        press("\u{1b}", 53)
        press("\u{1b}", 53)
        expect(!overlay.isOpen && panel.parent == nil && !panel.isVisible, "Escape at the stickers ends the mode")
    }

    /// A page `height` CSS pixels long: its first part blue, the ones below red. Returns the parts asked for.
    @MainActor @discardableResult
    private static func answerWholePage(_ fixture: Fixture, height: Int, more: String = "") -> [[String: Double]] {
        let metrics = "{\"cssContentSize\":{\"width\":900,\"height\":\(height)}\(more)}"
        guard let o = try? JSONSerialization.jsonObject(with: Data(metrics.utf8)) as? [String: Any], let shots = WholePageShots(metrics: o) else { fatalError("no page") }
        fixture.mainBrowser.reply(to: "Page.getLayoutMetrics", with: metrics)
        var clips: [[String: Double]] = []
        while clips.count < shots.clips.count {
            spin { fixture.mainBrowser.hasPending("Page.captureScreenshot") }
            guard let params = fixture.mainBrowser.replies.first(where: { $0.method == "Page.captureScreenshot" })?.params else { return clips }
            // Before each part comes the page as it shows, to lie over it while Chromium lays all of it out (PageCaptureFreeze).
            let clip = (try? JSONSerialization.jsonObject(with: Data(params.utf8)) as? [String: Any])?["clip"] as? [String: Double]
            let size = clip.map { CGSize(width: $0["width"]! * $0["scale"]!, height: $0["height"]! * $0["scale"]!) } ?? CGSize(width: 900, height: 770)
            fixture.answerScreenshot(from: fixture.mainBrowser, color: clips.isEmpty ? .blue : .red, size: size, once: true)
            if let clip { clips.append(clip) }
        }
        return clips
    }

    /// Full Page takes all of the page, also below what shows, and keeps the picture Chromium made of it.
    // promise: bug-2333
    @MainActor
    private static func checkFullPage() {
        for (height, edits) in [(2310, true), (20_000, false)] {
            let fixture = Fixture()
            defer { fixture.close() }
            var captured: Data?
            fixture.main.onCaptureFinished = { captured = $0 == .save ? $1 : nil }
            let (panel, view, overlay) = openCapture(fixture)
            view.keyDown(with: key("3", code: 20, in: panel))
            answerWholePage(fixture, height: height)
            expect(view.surface.face == .done && overlay.takenRect == nil, "Full Page takes the page")
            expect(view.stage.pieces.count == 3, "it comes together from three screens")
            expect(view.surface.buttons.contains { $0.action == .edit } == edits, "only a page too long for the tools can't be drawn on")
            _ = view.performKeyEquivalent(with: key("e", code: 14, modifiers: .command, in: panel))
            expect(edits || (overlay.isOpen && overlay.editor == nil), "nor with Command-E")
            expect(view.performKeyEquivalent(with: key("s", code: 1, modifiers: .command, in: panel)), "Command-S saves it, also while the screens are still flying")
            expect(captured.flatMap { NSBitmapImageRep(data: $0) }.map { [$0.pixelsWide, $0.pixelsHigh] } == [900, height], "at its full length")
        }
    }

    /// Escape ends a full page that is still on its way, a page that gives no picture says so, and neither ends the mode.
    // promise: bug-2334
    @MainActor
    private static func checkFullPageGivesUp() {
        let fixture = Fixture()
        defer { fixture.close() }
        let (panel, view, overlay) = openCapture(fixture)
        view.keyDown(with: key("3", code: 20, in: panel))
        view.keyDown(with: key("\u{1b}", code: 53, in: panel))
        expect(overlay.isOpen && view.surface.face == .pick, "Escape goes back to the stickers")
        answerWholePage(fixture, height: 2310)
        expect(view.surface.face == .pick, "and the late picture is not shown")
        view.keyDown(with: key("3", code: 20, in: panel))
        fixture.mainBrowser.fail("Page.getLayoutMetrics", with: "gone")
        spin { view.surface.face == .pick }
        expect(overlay.isOpen && view.surface.face == .pick && fixture.main.toasts == [ToastMessage.captureFailed.text], "a page without a picture says so")
        view.keyDown(with: key("3", code: 20, in: panel))
        overlay.close()
        answerWholePage(fixture, height: 2310)
        expect(!overlay.isOpen && fixture.main.captureOverlay == nil, "a picture that comes after the mode ended changes nothing")
    }

    /// A zoomed page is taken to its right edge and its end, and one longer than Chromium's biggest picture in parts joined
    /// in their order.
    // promise: bug-2337
    @MainActor
    private static func checkZoomedAndLongPages() {
        let zoomed = #","contentSize":{"width":2700,"height":6000},"cssVisualViewport":{"clientWidth":900,"zoom":1.5},"visualViewport":{"clientWidth":2700}"#
        let fixture = Fixture()
        defer { fixture.close() }
        let (panel, view, _) = openCapture(fixture)
        view.keyDown(with: key("3", code: 20, in: panel))
        let clips = answerWholePage(fixture, height: 2000, more: zoomed)
        expect(clips.map { [$0["width"], $0["height"]] } == [[1350, 3000]], "a page at 150 % is asked for in points, not in its own pixels")
        view.keyDown(with: key("\u{1b}", code: 53, in: panel))
        view.keyDown(with: key("3", code: 20, in: panel))
        var captured: Data?
        fixture.main.onCaptureFinished = { captured = $0 == .copy ? $1 : nil }
        expect(answerWholePage(fixture, height: 20_000).map { $0["y"] } == [0, 16_384], "a long page comes in two parts")
        spin { view.surface.face == .done }
        view.keyDown(with: key("\r", code: 36, in: panel))
        let picture = captured.flatMap { NSBitmapImageRep(data: $0) }
        let colors = [16_383, 16_384].map { picture?.colorAt(x: 450, y: $0)?.usingColorSpace(.deviceRGB) }
        expect(picture?.pixelsHigh == 20_000 && colors[0]?.blueComponent ?? 0 > 0.9 && colors[1]?.redComponent ?? 0 > 0.9, "and they are one picture, the first on top")
        // One too big for the memory is joined smaller, its parts still meeting.
        let parts = [NSColor.blue, .red].map { color -> String in
            let context = CapturePixels.context(200, 640, CGColorSpace(name: CGColorSpace.displayP3))!
            context.setFillColor(color.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 640))
            return "{\"data\":\"\(CapturePixels.png(context.makeImage()!)!.base64EncodedString())\"}"
        }
        let small = CapturePixels.picture(WholePageShots.Taken(answers: parts, scale: 0.75)).map { NSBitmapImageRep(cgImage: $0.image) }
        let meet = [479, 480].map { small?.colorAt(x: 75, y: $0)?.usingColorSpace(.sRGB) }
        expect(small.map { [$0.pixelsWide, $0.pixelsHigh] } == [150, 960] && meet[0]?.blueComponent ?? 0 > 0.9 && meet[1]?.redComponent ?? 0 > 0.9
               && meet[1]?.blueComponent ?? 1 < 0.3, "a page too big for the memory is made smaller as it is joined")
    }

    /// The buttons' keys and the stickers' numbers work on a keyboard that types something else on them.
    // promise: bug-2338
    @MainActor
    private static func checkOtherKeyboards() {
        KeyboardLayoutCharacters.testLayout = "com.apple.keylayout.Russian"
        defer { KeyboardLayoutCharacters.testLayout = nil }
        let fixture = Fixture()
        defer { fixture.close() }
        var finished: CaptureOverlay.Action?
        fixture.main.onCaptureFinished = { action, _ in finished = action }
        let (panel, view, overlay) = openCapture(fixture)
        view.keyDown(with: key("é", code: 19, in: panel))
        expect(view.surface.face == .done, "the 2 key takes the visible page on a French keyboard")
        expect(view.performKeyEquivalent(with: key("с", code: 8, modifiers: .command, in: panel)) && !overlay.isOpen && finished == .copy,
               "Command and the C key copy on a Russian keyboard")
    }

    /// Escape while an area is drawn gives up that area only, and the rest of the drag does nothing.
    // promise: bug-2339
    @MainActor
    private static func checkEscapeInADrag() {
        let fixture = Fixture()
        defer { fixture.close() }
        let (panel, view, overlay) = openCapture(fixture)
        func mouse(_ type: NSEvent.EventType, _ p: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: view.convert(p, to: nil), modifierFlags: [], timestamp: 1, windowNumber: panel.windowNumber,
                               context: nil, eventNumber: 0, clickCount: 1, pressure: 0)!
        }
        for (start, face) in [("", CaptureStage.Face.pick), ("1", .hint)] {
            if !start.isEmpty { view.keyDown(with: key(start, code: 18, in: panel)) }
            view.mouseDown(with: mouse(.leftMouseDown, NSPoint(x: 100, y: 100)))
            view.mouseDragged(with: mouse(.leftMouseDragged, NSPoint(x: 300, y: 260)))
            view.keyDown(with: key("\u{1b}", code: 53, in: panel))
            expect(overlay.isOpen && view.surface.face == face, "Escape in a drag goes back to where it began")
            view.mouseDragged(with: mouse(.leftMouseDragged, NSPoint(x: 320, y: 280)))
            view.mouseUp(with: mouse(.leftMouseUp, NSPoint(x: 320, y: 280)))
            expect(view.surface.face == face && overlay.takenRect == nil, "and letting go takes nothing")
        }
    }

    /// The second click of a double-click, and a press while the picture is still on its way, don't throw it away.
    // promise: bug-2340
    @MainActor
    private static func checkSecondClick() {
        let fixture = Fixture()
        defer { fixture.close() }
        let (panel, view, overlay) = openCapture(fixture)
        func press(_ clicks: Int) {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: view.convert(NSPoint(x: 894, y: 300), to: nil), modifierFlags: [], timestamp: 1,
                                              windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 0)!
                if type == .leftMouseDown { view.mouseDown(with: event) } else { view.mouseUp(with: event) }
            }
        }
        view.surface.stickers[1].press()
        press(1)
        expect(view.surface.face == .done && overlay.takenRect == view.bounds, "a press before the picture is there keeps it")
        spin { view.stage.isWhole && !view.stage.hanging.contains(CGPoint(x: 894, y: 300)) }
        press(2)
        expect(view.surface.face == .done && overlay.takenRect == view.bounds, "a double-click keeps it")
        press(1)
        expect(view.surface.face == .hint && overlay.takenRect == nil, "a press beside it starts over")
    }

    /// With the keyboard on a sticker (macOS's keyboard navigation) Return takes that one, and once the stickers are gone the
    /// keys are Capture's again: Escape did nothing after that.
    // promise: bug-2341
    @MainActor
    private static func checkFocusedSticker() {
        let fixture = Fixture()
        defer { fixture.close() }
        let (panel, view, _) = openCapture(fixture)
        _ = panel.makeFirstResponder(view.surface.stickers[0])
        expect(view.surface.stickers.map(\.picked) == [true, false, false], "a sticker with the keyboard on it is lit")
        view.surface.stickers[0].keyDown(with: key("\r", code: 36, in: panel))
        expect(view.surface.face == .hint && panel.firstResponder === view, "Return takes it, and the keys go back to Capture")
        let off = NSEvent.enterExitEvent(with: .mouseExited, location: .zero, modifierFlags: [], timestamp: 1, windowNumber: panel.windowNumber,
                                         context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
        view.keyDown(with: key("\u{1b}", code: 53, in: panel))
        view.keyDown(with: key("\u{F703}", code: 124, in: panel))
        view.mouseExited(with: off)
        expect(!view.surface.stickers.contains(where: \.picked) && view.stage.end(.frame) == 0, "a pointer that leaves the page leaves no sticker lit")
    }

    /// A very long page is shown from its beginning, middle and end, small enough for the memory; what is copied stays whole.
    // promise: bug-2335
    private static func checkWholePagePixels() {
        let (w, h) = (1800, 15_000)
        let page = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        // Red at the top, green in the middle, blue at the end.
        for (i, color) in [(0, CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)), (1, CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)), (2, CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))] {
            page.setFillColor(color)
            page.fill(CGRect(x: 0, y: i * h / 3, width: w, height: h / 3))
        }
        let png = MainActor.assumeIsolated { CaptureView.png(page.makeImage()!)! }
        guard let whole = CaptureWholePage.make(WholePageShots.Taken(answers: ["{\"data\":\"\(png.base64EncodedString())\"}"]), screen: CGSize(width: 900, height: 770)) else {
            return expect(false, "a long page gives its pictures")
        }
        expect(whole.png == png && whole.image.height == h, "the picture to keep is the page's own")
        expect(whole.shown.width * whole.shown.height <= 12_100_000 && whole.grey?.height == whole.shown.height, "the one on screen is no bigger than it needs to be")
        expect(whole.heights.count == 3, "from three places")
        let shown = NSBitmapImageRep(cgImage: whole.shown), all = whole.heights.reduce(0, +)
        for (at, name, i) in [(0.02, "beginning", 0), (0.98, "end", 2), (Double(whole.heights[0] + whole.heights[1] / 2) / Double(all), "middle", 1)] {
            let c = shown.colorAt(x: whole.shown.width / 2, y: Int(at * Double(whole.shown.height)))!.usingColorSpace(.sRGB)!
            expect([c.redComponent, c.greenComponent, c.blueComponent].enumerated().allSatisfy { ($1 > 0.9) == ($0 == i) }, "the page's \(name) is in its place")
        }
        // Green meets blue inside the middle part; where parts were left out there is a white tear.
        let tear = shown.colorAt(x: 13 * whole.shown.width / 900, y: Int(whole.heights[0] / all * CGFloat(whole.shown.height)))!.usingColorSpace(.sRGB)!
        expect(min(tear.redComponent, tear.greenComponent, tear.blueComponent) > 0.9, "a tear shows where a part is left out")
        expect(CaptureWholePage.make(nil, screen: CGSize(width: 900, height: 770)) == nil, "no reply gives none")
    }

    /// A picture that is copied flies on over the browser, in a window that lets every click through and is gone afterwards;
    /// with Reduce Motion too. A page that closes takes its capture with it at once.
    // promise: bug-2336
    @MainActor
    private static func checkFarewell() {
        defer { ReduceMotion.force(nil) }
        for still in [false, true] {
            ReduceMotion.force(still)
            let fixture = Fixture()
            defer { fixture.close() }
            let (panel, view, _) = openCapture(fixture)
            view.keyDown(with: key("2", code: 19, in: panel))
            _ = view.performKeyEquivalent(with: key("c", code: 8, modifiers: .command, in: panel))
            weak var last = view.window
            expect(!panel.isVisible && last?.ignoresMouseEvents == true && last?.parent === fixture.mainWindow, "the page can be clicked at once")
            expect(last.map { $0.frame.contains(fixture.mainWindow.frame) } == true, "over the whole window")
            spin { last?.isVisible != true }
            expect(last?.isVisible != true && fixture.mainWindow.childWindows?.contains { $0.ignoresMouseEvents } != true, "and gone afterwards")
        }
        let fixture = Fixture()
        defer { fixture.close() }
        let (_, view, overlay) = openCapture(fixture)
        overlay.close()
        expect(view.window?.isVisible != true, "a page that goes leaves nothing of its capture")
    }

    @MainActor
    private static func checkEditAgain() {
        let fixture = Fixture()
        let make = CaptureEditors.make
        CaptureEditors.make = { StandInEditor(frame: $0, image: $1) }
        defer { fixture.close(); CaptureEditors.make = make }
        pressCapture(fixture)
        fixture.answerScreenshots()
        guard let overlay = fixture.main.captureOverlay else { fatalError("no capture overlay") }
        overlay.lift(CGRect(x: 20, y: 20, width: 160, height: 120))
        func edit() {
            _ = overlay.debugMenu(run: "Edit")
            spin { overlay.editor != nil }
        }
        edit()
        guard let first = overlay.editor as? StandInEditor else { fatalError("no first edit") }
        first.finish()
        edit()
        expect(first === overlay.editor, "Edit again keeps the same annotation sheet")
        overlay.editor?.finish()
        expect(overlay.editor == nil, "a second edit returns to the menu")
        overlay.lift(CGRect(x: 40, y: 40, width: 120, height: 100))
        edit()
        guard let second = overlay.editor as? StandInEditor else { fatalError("no edit for new selection") }
        expect(first.discarded && second !== first, "a new selection discards the old edit")
        second.finish()
        overlay.close()
        expect(second.discarded, "ending the capture discards the closed editor")
    }

    /// Arc's Edit row (bug-851): the capture opens in the image editor over the page, Escape and ⌘ keys stay in it
    /// rather than ending the capture, and once it closes the menu's rows take the edited capture. The editor here
    /// is a stand-in that paints the capture blue; the real one's drawing is checked in the easel canvas harness.
    // promise: bug-851
    @MainActor
    private static func checkEditRow() {
        let fixture = Fixture()
        weak var made: StandInEditor?
        CaptureEditors.make = { frame, image in
            let editor = StandInEditor(frame: frame, image: image)
            made = editor
            return editor
        }
        defer {
            fixture.close()
            CaptureEditors.make = { _, _ in nil }
        }
        var captured: Data?
        fixture.main.onCaptureFinished = { action, png in
            if action == .copy { captured = png }
        }
        pressCapture(fixture)
        fixture.answerScreenshots()
        let panel = fixture.peekPanel()
        let view = panel.contentView!
        let start = NSPoint(x: 30, y: 30), end = NSPoint(x: 190, y: 150)
        for (type, point) in [(NSEvent.EventType.leftMouseDown, start), (.leftMouseDragged, end), (.leftMouseUp, end)] {
            let event = NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: [],
                                          timestamp: 1, windowNumber: panel.windowNumber, context: nil,
                                          eventNumber: 0, clickCount: 1, pressure: 0)!
            switch type {
            case .leftMouseDown: view.mouseDown(with: event)
            case .leftMouseDragged: view.mouseDragged(with: event)
            default: view.mouseUp(with: event)
            }
        }
        guard let overlay = fixture.main.captureOverlay else { fatalError("no capture overlay") }
        expect(overlay.debugMenu(run: "Edit").contains("Edit"), "the menu has Arc's Edit row")
        spin { overlay.editor != nil }
        expect(overlay.editor != nil && made?.superview === view, "Edit opens the editor over the capture")
        view.keyDown(with: key("\u{1b}", code: 53, in: panel))
        view.cancelOperation(nil)
        expect(overlay.isOpen && overlay.editor != nil, "Escape leaves the editor open, as in Arc")
        _ = view.performKeyEquivalent(with: key("z", code: 6, modifiers: .command, in: panel))
        expect(overlay.isOpen && overlay.editor != nil, "a ⌘ key in the editor doesn't end the capture")
        overlay.editor?.finish()
        expect(overlay.editor == nil && made?.superview == nil, "closing the editor brings the capture and its menu back")
        expect(view.performKeyEquivalent(with: key("c", code: 8, modifiers: .command, in: panel)), "Command-C copies the capture")
        guard let captured, let image = NSBitmapImageRep(data: captured)?.cgImage,
              let color = NSBitmapImageRep(cgImage: image).colorAt(x: image.width / 2, y: image.height / 2)?.usingColorSpace(.deviceRGB)
        else { return expect(false, "Copy after Edit produced a PNG") }
        expect(color.blueComponent > 0.95 && color.redComponent < 0.05, "Copy takes the edited capture, not the page as taken")
        let expected = ContentCapture.pixelRect(for: NSRect(x: 30, y: 30, width: 160, height: 120),
                                               pageSize: view.bounds.size, imageSize: NSSize(width: 640, height: 480))
        expect(image.width == Int(expected.width) && image.height == Int(expected.height), "the edited capture keeps its size")
    }

    @MainActor
    private static func checkLateScreenshots() {
        for change in ["parked", "closing", "hidden", "replaced", "closed"] {
            let fixture = Fixture()
            defer { fixture.close() }
            pressCapture(fixture)
            switch change {
            case "parked": fixture.peek.isParked = true
            case "closing": fixture.peek.closingPeek = true
            case "hidden": fixture.peekBrowser.containerView.isHidden = true
            case "replaced": fixture.peek.browser = fixture.mainBrowser
            default: fixture.peekBrowser.isClosed = true
            }
            fixture.answerScreenshots()
            expect(fixture.peekWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
                   "a late screenshot must not open capture after Peek is \(change)")
            expect(fixture.mainWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
                   "an unavailable Peek must not fall back to capturing the main page")
        }
    }

    @MainActor
    private static func checkFailureRecovery() {
        let fixture = Fixture()
        defer { fixture.close() }
        pressCapture(fixture)
        fixture.peekBrowser.fail("Page.captureScreenshot", with: "capture failed")
        expect(fixture.peekWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
               "a failed screenshot creates no panel")
        pressCapture(fixture)
        fixture.answerScreenshots()
        expect(fixture.peekPanel().isVisible, "capture can be started again after a screenshot failure")
        fixture.main.closeCapture(in: fixture.peek)
        expect(fixture.peekWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
               "closing Peek's capture removes its panel")
    }

    @MainActor
    private static func checkCancelledScreenshot() {
        let fixture = Fixture()
        defer { fixture.close() }
        pressCapture(fixture)
        fixture.peek.isParked = true
        fixture.main.closeCapture(in: fixture.peek)
        fixture.peek.isParked = false
        fixture.answerScreenshots()
        expect(fixture.peekWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
               "returning to Peek must not reopen a cancelled capture when its screenshot arrives")

        fixture.main.captureOverlay?.close()
        pressCapture(fixture)
        fixture.peek.isParked = true
        fixture.main.closeCapture(in: fixture.peek)
        fixture.peek.isParked = false
        fixture.main.capturePage()
        fixture.answerScreenshot(from: fixture.peekBrowser, color: .red)
        fixture.main.capturePage()
        fixture.answerScreenshot(from: fixture.mainBrowser, color: .blue)
        let panels = fixture.mainWindow.childWindows?.filter { $0 is CapturePanel } ?? []
        expect(panels.count == 1 && panels[0].isVisible,
               "cancelling Peek frees capture for the main window and stale replies leave the new request intact")
        expect(fixture.peekWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
               "a cancelled Peek request never takes focus back from the main capture")
    }

    @MainActor
    private static func checkCancelledImageLookup() {
        let results: [String?] = [#"{"result":{"value":{"x":20,"y":20,"width":160,"height":120}}}"#, nil]
        for result in results {
            let fixture = Fixture()
            defer { fixture.close() }
            fixture.main.capturePage(liftImageAt: NSPoint(x: 30, y: 30), in: fixture.peek)
            fixture.peek.isParked = true
            fixture.main.closeCapture(in: fixture.peek)
            fixture.peek.isParked = false
            fixture.main.capturePage()
            fixture.peekBrowser.reply(to: "\(PageScript.world):Runtime.evaluate", with: result)
            fixture.answerScreenshots()
            let panels = fixture.mainWindow.childWindows?.filter { $0 is CapturePanel } ?? []
            expect(panels.count == 1 && panels[0].isVisible,
                   "a cancelled image lookup leaves the main window's new capture request intact")
            expect(fixture.peekWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
                   "a cancelled image lookup must not open capture when Peek returns")
        }
    }

    @MainActor
    private static func checkMainWindow() {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.main.capturePage()
        fixture.answerScreenshots()
        guard let panel = fixture.mainWindow.childWindows?.first(where: { $0 is CapturePanel }) else {
            fatalError("The main window's capture panel is missing")
        }
        expect(panel.isVisible && panel.parent === fixture.mainWindow, "normal capture still belongs to the main window")
        fixture.main.closeCapture(in: fixture.peek)
        expect(panel.isVisible && panel.parent === fixture.mainWindow, "closing Peek's capture leaves another window's capture alone")
        fixture.main.capturePage()
        expect(panel.parent == nil && !panel.isVisible, "normal capture still toggles off")
    }

    /// bug-835: Capture (⇧⌘2) works in an ordinary Little Window (not only Peek), attaching to the
    /// Little Window's own page, toggling off on a second press, staying idle on an empty ⌥⌘N card,
    /// and never leaking capture to the main browser window behind it.
    // promise: bug-835
    @MainActor
    private static func checkLittleWindow() {
        for childHosted in [false, true] {
            let fixture = Fixture(childHosted: childHosted)
            defer { fixture.close() }
            fixture.peek.isPeek = false
            fixture.peek.peekParent = nil
            pressCapture(fixture)
            fixture.answerScreenshots()
            let panel = fixture.peekWindow.childWindows?.first(where: { $0 is CapturePanel })
            expect(panel != nil && panel?.parent === fixture.peekWindow && panel?.isVisible == true,
                   "Capture (Command-Shift-2) opens over an ordinary Little Window")
            expect(panel?.frame == fixture.pageRect, "capture covers the Little Window's actual page viewport")
            expect(fixture.mainWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
                   "an ordinary Little Window does not send capture to the main page")
            if let contents = panel?.contentView?.layer?.sublayers?.first?.contents,
               CFGetTypeID(contents as CFTypeRef) == CGImage.typeID {
                expectRed(contents as! CGImage)
            } else {
                expect(false, "the Little Window capture's page image is present")
            }
            pressCapture(fixture)
            expect(panel?.parent == nil && panel?.isVisible != true,
                   "the second capture command closes the Little Window's capture")
            expect(fixture.peekWindow.isVisible, "ending capture keeps the Little Window open")
        }

        // An empty Little Card (⌥⌘N) or a Little Window with no page yet stays quiet and never captures main.
        for empty in ["card", "noPage"] {
            let fixture = Fixture()
            defer { fixture.close() }
            fixture.peek.isPeek = false
            fixture.peek.peekParent = nil
            if empty == "card" { fixture.peek.isCard = true } else { fixture.peek.hasPage = false }
            pressCapture(fixture)
            fixture.answerScreenshots()
            expect(fixture.peekWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
                   "an empty Little Window (\(empty)) does not open capture")
            expect(fixture.mainWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
                   "an empty Little Window (\(empty)) does not fall back to capturing the main page")
        }

        // Starting capture while the main window already has an overlay open switches capture to the Little Window.
        do {
            let fixture = Fixture()
            defer { fixture.close() }
            fixture.peek.isPeek = false
            fixture.peek.peekParent = nil
            fixture.main.capturePage()
            fixture.answerScreenshots()
            expect(fixture.mainWindow.childWindows?.contains(where: { $0 is CapturePanel }) == true,
                   "main window capture is open first")
            pressCapture(fixture)
            fixture.answerScreenshots()
            expect(fixture.mainWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
                   "capturing in a Little Window closes the main window's capture")
            expect(fixture.peekWindow.childWindows?.contains(where: { $0 is CapturePanel }) == true,
                   "capturing in a Little Window opens capture over the Little Window even if main had one open")
            fixture.peek.closeCapture()
            expect(fixture.peekWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
                   "closing the Little Window's capture removes its panel")
            expect(!fixture.peek.handleCapture(action: "reload"), "other commands remain with their existing handlers")
        }

        // Capture Image… from the context menu works on an ordinary Little Window too.
        do {
            let fixture = Fixture()
            defer { fixture.close() }
            fixture.peek.isPeek = false
            fixture.peek.peekParent = nil
            fixture.peek.captureImage(at: NSPoint(x: 30, y: 30))
            fixture.peekBrowser.reply(to: "\(PageScript.world):Runtime.evaluate",
                                      with: #"{"result":{"value":{"x":20,"y":20,"width":160,"height":120}}}"#)
            fixture.answerScreenshots()
            expect(fixture.peekWindow.childWindows?.contains(where: { $0 is CapturePanel }) == true,
                   "Capture Image opens over an ordinary Little Window")
            fixture.peek.closeCapture()
            expect(fixture.peekWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
                   "closing after Capture Image removes the Little Window's capture panel")
        }

        // Switching browser hosts while a Little Window capture request is still pending cancels
        // the original host's request so a late screenshot cannot reopen capture after closeCapture().
        for viaImage in [false, true] {
            let fixture = Fixture()
            defer { fixture.close() }
            let secondWindow = NSWindow(contentRect: NSRect(x: -12000, y: -10000, width: 1100, height: 800),
                                        styleMask: [.borderless], backing: .buffered, defer: false)
            secondWindow.isReleasedWhenClosed = false
            defer { secondWindow.close() }
            let secondHost = MainWindowController(window: secondWindow)
            fixture.peek.isPeek = false
            fixture.peek.peekParent = nil
            pressCapture(fixture)
            fixture.peek.captureHost = secondHost
            if viaImage {
                fixture.peek.captureImage(at: NSPoint(x: 30, y: 30))
            } else {
                pressCapture(fixture)
            }
            fixture.peek.closeCapture()
            fixture.answerScreenshots()
            fixture.answerScreenshots()
            expect(fixture.peekWindow.childWindows?.contains(where: { $0 is CapturePanel }) != true,
                   "switching capture host while pending (\(viaImage ? "image" : "page")) cancels the first host's request")
        }

        // Capture toasts (Messages unavailable, capture failed) surface on the Little Window itself.
        do {
            let fixture = Fixture()
            defer { fixture.close() }
            fixture.main.showCaptureToast(.noMessages, in: fixture.peek)
            expect(fixture.peek.toasts == [ToastMessage.noMessages.text] && fixture.main.toasts.isEmpty,
                   "Messages unavailable toast surfaces on the Little Window when capture started there")
            fixture.main.showCaptureToast(.noMessages, in: nil)
            expect(fixture.main.toasts == [ToastMessage.noMessages.text],
                   "Messages unavailable toast surfaces on the main window for main-window capture")
            pressCapture(fixture)
            fixture.peekBrowser.fail("Page.captureScreenshot", with: "boom")
            expect(fixture.peek.toasts.last == ToastMessage.captureFailed.text,
                   "a failed Little Window screenshot surfaces its toast on the Little Window")
        }
    }

    /// bug-451: the pointer on a title line lights Arc's choice, the card around it; holding ⌥ lights
    /// the line itself without asking the page again, letting go lights the card, and a click with
    /// ⌥ held takes the line.
    // promise: bug-451
    @MainActor
    private static func checkOptionPicksDeeper() {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.main.capturePage()
        fixture.answerScreenshots()
        guard let overlay = fixture.main.captureOverlay, let panel = fixture.mainWindow.childWindows?.first(where: { $0 is CapturePanel }),
              let view = panel.contentView else { fatalError("The main window's capture panel is missing") }
        let isolated = "\(PageScript.world):Runtime.evaluate"
        fixture.mainBrowser.reply(to: isolated, with: #"{"result":{"value":2}}"#)  // devicePixelRatio
        let title = CGRect(x: 40, y: 221, width: 103, height: 19), card = CGRect(x: 40, y: 40, width: 300, height: 300)
        let at = view.convert(NSPoint(x: 60, y: 230), to: nil)
        func mouse(_ type: NSEvent.EventType, _ flags: NSEvent.ModifierFlags) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: at, modifierFlags: flags, timestamp: 1, windowNumber: panel.windowNumber,
                               context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)!
        }
        func option(_ held: Bool) -> NSEvent {
            NSEvent.keyEvent(with: .flagsChanged, location: at, modifierFlags: held ? .option : [], timestamp: 1, windowNumber: panel.windowNumber,
                             context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 58)!
        }
        view.mouseMoved(with: mouse(.mouseMoved, []))
        // The page's answer: the line, its heading and its card under the pointer, in device pixels.
        let k = Double(panel.backingScaleFactor)
        func row(_ tag: String, _ r: CGRect, inline: Bool = false) -> String {
            #"{"tag":"\#(tag)","inline":\#(inline),"shadow":false,"w":\#(r.width),"h":\#(r.height),"x":\#(r.minX * k),"y":\#(r.minY * k),"width":\#(r.width * k),"height":\#(r.height * k)}"#
        }
        let stack = [row("A", title, inline: true), row("H3", CGRect(x: 40, y: 220, width: 300, height: 20)), row("DIV", card)]
        fixture.mainBrowser.reply(to: isolated, with: #"{"result":{"value":{"view":{"w":900,"h":770},"stack":["# + stack.joined(separator: ",") + "]}}}")
        // The overlay takes the answer on the main queue.
        spin { overlay.pickedElement == card }
        expect(overlay.pickedElement == card, "the pointer on a title lights Arc's choice, its card")
        view.flagsChanged(with: option(true))
        expect(overlay.pickedElement == title, "holding Option lights the title line itself")
        expect(!fixture.mainBrowser.replies.contains(where: { $0.method == isolated }), "Option chooses again without asking the page")
        view.flagsChanged(with: option(false))
        expect(overlay.pickedElement == card, "letting go of Option lights the card again")
        view.flagsChanged(with: option(true))
        view.mouseDown(with: mouse(.leftMouseDown, .option))
        view.mouseUp(with: mouse(.leftMouseUp, .option))
        expect(overlay.takenRect == title, "a click with Option held captures the title line")
    }

    @MainActor
    private static func pressCapture(_ fixture: Fixture) {
        guard let action = KeyBindingRegistry.shared.action(for: captureKey(in: fixture.peekWindow)) else {
            fatalError("Command-Shift-2 has no binding")
        }
        expect(fixture.peek.handleCapture(action: action.id), "Peek handles its capture command")
    }

    @MainActor
    private static func captureKey(in window: NSWindow) -> NSEvent {
        key("2", code: 19, modifiers: [.command, .shift], in: window)
    }

    @MainActor
    private static func key(_ characters: String, code: UInt16, modifiers: NSEvent.ModifierFlags = [], in window: NSWindow) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 1,
                         windowNumber: window.windowNumber, context: nil, characters: characters,
                         charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
    }

    private static func expectRed(_ image: CGImage) {
        guard let color = NSBitmapImageRep(cgImage: image).colorAt(x: image.width / 2, y: image.height / 2)?.usingColorSpace(.deviceRGB) else {
            fatalError("The capture's pixels cannot be read")
        }
        expect(color.redComponent > 0.95 && color.blueComponent < 0.05, "capture contains Peek's red page, not the main page's blue pixels")
    }

    /// Runs the main run loop until `condition` holds, for at most `timeout` seconds. A fixed 0.1 s was too short
    /// under Nightly's sanitizers (4-10 of these checks failed there, none on a Mac); the expect after it still fails
    /// when the condition never comes.
    @MainActor
    private static func spin(timeout: TimeInterval = 5, until condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        if !condition() { failures += 1; print("FAIL: \(message)") }
    }
}

@MainActor
private final class Fixture {
    let mainWindow: NSWindow
    let peekWindow: NSWindow
    let mainBrowser: HashBrowser
    let peekBrowser: HashBrowser
    let main: MainWindowController
    let peek: LittleWindowController
    let page: NSView
    private let host: NSWindow?

    var pageRect: NSRect { page.window!.convertToScreen(page.convert(page.bounds, to: nil)) }

    init(childHosted: Bool = false) {
        mainWindow = NSWindow(contentRect: NSRect(x: -12000, y: -10000, width: 1100, height: 800),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        peekWindow = NSPanel(contentRect: NSRect(x: -11700, y: -9850, width: 700, height: 540),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        mainWindow.isReleasedWhenClosed = false
        peekWindow.isReleasedWhenClosed = false
        mainBrowser = HashBrowser(frame: NSRect(x: 180, y: 10, width: 900, height: 770), url: "https://main.test/", delegate: nil,
                                 incognito: false, profilePath: nil)
        peekBrowser = HashBrowser(frame: NSRect(x: 8, y: 8, width: 684, height: 490), url: "https://peek.test/", delegate: nil,
                                 incognito: false, profilePath: nil)
        main = MainWindowController(window: mainWindow)
        main.browsers.visibleRuntime = TabRuntime(browser: mainBrowser)
        peek = LittleWindowController(window: peekWindow)
        peek.browser = peekBrowser
        peek.peekParent = main
        peek.captureHost = main
        mainWindow.contentView!.addSubview(mainBrowser.containerView)
        if childHosted {
            let frame = peekWindow.convertToScreen(peekBrowser.containerView.frame)
            let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            page = NSView(frame: NSRect(x: 4, y: 6, width: 676, height: 474))
            window.contentView!.addSubview(page)
            peekWindow.addChildWindow(window, ordered: .above)
            peekBrowser.hostWindow = window
            host = window
        } else {
            page = peekBrowser.containerView
            peekWindow.contentView!.addSubview(page)
            host = nil
        }
        mainWindow.addChildWindow(peekWindow, ordered: .above)
        mainWindow.orderFront(nil)
        peekWindow.orderFront(nil)
        host?.orderFront(nil)
    }

    func peekPanel() -> NSWindow {
        guard let panel = peekWindow.childWindows?.first(where: { $0 is CapturePanel }) else {
            fatalError("Peek's capture panel is missing")
        }
        return panel
    }

    func answerScreenshots() {
        for (browser, color) in [(mainBrowser, NSColor.blue), (peekBrowser, NSColor.red)] {
            answerScreenshot(from: browser, color: color)
        }
    }

    func answerScreenshot(from browser: HashBrowser, color: NSColor, size: CGSize = CGSize(width: 640, height: 480), once: Bool = false) {
        while browser.replies.contains(where: { $0.method == "Page.captureScreenshot" }) {
            let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.setFillColor(color.cgColor)
            context.fill(CGRect(origin: .zero, size: size))
            let png = CaptureView.png(context.makeImage()!)!
            browser.reply(to: "Page.captureScreenshot", with: "{\"data\":\"\(png.base64EncodedString())\"}")
            if once { break }
        }
        // The pixels are made on a queue of their own (CapturePixels) and come back on the main queue: wait for both,
        // so a check sees the overlay the reply brings.
        let deadline = Date().addingTimeInterval(5)
        while CapturePixels.pending.withLock({ $0 }) > 0 && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
    }

    func close() {
        main.captureOverlay?.close()
        if let host { peekWindow.removeChildWindow(host); host.close() }
        mainWindow.removeChildWindow(peekWindow)
        peekWindow.close()
        mainWindow.close()
    }
}

/// Capture's editor in this harness: closing paints the capture blue, so the test can tell an edited capture.
@MainActor
private final class StandInEditor: NSView, CaptureEditing {
    var onDone: (CGImage) -> Void = { _ in }
    private let image: CGImage

    init(frame: NSRect, image: CGImage) {
        self.image = image
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError() }

    func focus() {}
    private(set) var discarded = false
    func discard() { discarded = true; removeFromSuperview() }

    func finish() {
        let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        removeFromSuperview()
        onDone(ctx.makeImage()!)
    }
}
