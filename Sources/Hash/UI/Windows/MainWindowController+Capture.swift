import AppKit
import HashEngine
import ImageIO

extension MainWindowController {
    /// Capture (⇧⌘2 again closes it): an area, the visible page or all of it is taken, then copied, saved or sent
    /// (CaptureOverlay).
    /// Chromium draws the picture it works on (Page.captureScreenshot), so it holds the page
    /// whatever display the window is on and whatever is in front of it.
    /// `liftImageAt` (Capture Image… on an image, page points from its top left): the image there
    /// is taken at once.
    func capturePage(liftImageAt point: NSPoint? = nil, in peek: LittleWindowController? = nil) {
        if let open = captureOverlay, open.isOpen {
            let sameWindow = open.parentWindow === (peek?.window ?? self.window)
            open.close(fades: point == nil && sameWindow)
            if point == nil && sameWindow { return }
        }
        guard captureRequest == nil, let source = captureSource(in: peek) else { return }
        let b = source.browser
        let request = UUID()
        captureRequest = (request, source.window)
        guard let point else { takeCapture(b, liftImageAt: nil, in: peek, request: request); return }
        // Where the image is first: the picture is taken with the menu already closed.
        let scale = source.window.backingScaleFactor
        let script = ContentCapture.imageRectScript(x: point.x * scale, y: point.y * scale)
        let params = (try? JSONSerialization.data(withJSONObject: ["expression": script, "returnByValue": true]))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        b.evaluate(inIsolatedWorld: PageScript.world, params: params) { [weak self, weak b] result, _ in
            MainActor.assumeIsolated {
                guard let self, self.captureRequest?.id == request else { return }
                guard let b else { self.captureRequest = nil; return }
                let value = result.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
                    .flatMap { ($0["result"] as? [String: Any])?["value"] as? [String: Any] }
                guard let value, let source = self.captureSource(in: peek), source.browser === b,
                      let rect = ContentCapture.elementRect(fromPicker: value, scale: scale, pageBounds: CGRect(origin: .zero, size: source.rect.size))
                else { self.captureRequest = nil; return }
                self.takeCapture(b, liftImageAt: rect, in: peek, request: request)
            }
        }
    }

    private func takeCapture(_ b: HashBrowser, liftImageAt image: CGRect?, in peek: LittleWindowController?, request: UUID,
                             staysWithoutKeys: Bool = false) {
        let lift = image
        b.captureScreenshot(params: #"{"format":"png","captureBeyondViewport":false}"#) { [weak self, weak b] shot, error in
            MainActor.assumeIsolated {
                guard let self, self.captureRequest?.id == request else { return }
                let failed = { [weak self] in
                    NSLog("Hash: capture failed: %@", error ?? "no data")
                    self?.showCaptureToast(.captureFailed, in: peek)
                }
                // No picture: the capture ends now, so another can start straight away.
                guard let shot else {
                    self.captureRequest = nil
                    if b != nil, self.captureSource(in: peek)?.browser === b { failed() }
                    return
                }
                // The page's pixels and their grey copy are made off the main thread (CapturePixels); the request
                // stays open until they're back, so a closed Little Window or a second capture still cancels it.
                CapturePixels.prepare(shot) { [weak self, weak b] pixels in
                    guard let self, self.captureRequest?.id == request else { return }
                    self.captureRequest = nil
                    guard let b, let source = self.captureSource(in: peek), source.browser === b else { return }
                    guard let pixels else { return failed() }
                    self.showCaptureOverlay(pixels, over: source, browser: b, lift: lift, in: peek, staysWithoutKeys: staysWithoutKeys)
                }
            }
        }
    }

    private func showCaptureOverlay(_ pixels: CapturePixels, over source: (browser: HashBrowser, window: NSWindow, rect: NSRect),
                                    browser b: HashBrowser, lift: CGRect?, in peek: LittleWindowController?, staysWithoutKeys: Bool) {
        let started = CACurrentMediaTime()
        let overlay = CaptureOverlay(over: source.window, pageRect: source.rect, pixels: pixels, browser: b)
        CaptureOverlay.noteBuilt(seconds: CACurrentMediaTime() - started)
        overlay.staysWithoutKeys = staysWithoutKeys
        let saving = captureSaving(peek ?? self)
        overlay.asksWhereToSave = saving.asks
        let inPeek = peek != nil
        overlay.downloads = { [weak self, weak peek] in
            guard let self else { return nil }
            if inPeek { return peek.flatMap { self.captureSaving($0).button } }
            return self.captureSaving(self).button
        }
        overlay.onFailure = { [weak self, weak peek] in self?.showCaptureToast(.captureFailed, in: peek) }
        overlay.onFinish = { [weak self] action, png in
            self?.captureFinished(action, png, in: peek)
        }
        captureOverlay = overlay
        if let lift { overlay.lift(lift) }
    }

    func hasCapture(in peek: LittleWindowController) -> Bool {
        guard let window = peek.window else { return false }
        return captureOverlay?.isOpen == true && captureOverlay?.parentWindow === window
    }

    func closeCapture(in peek: LittleWindowController) {
        guard let window = peek.window else { return }
        if captureRequest?.window === window { captureRequest = nil }
        if captureOverlay?.parentWindow === window { captureOverlay?.close() }
    }

    /// Shows a Capture toast on the Little Window when Capture originated there, else on this window (bug-835).
    func showCaptureToast(_ message: ToastMessage, in peek: LittleWindowController?) {
        if let peek { peek.showToast(message) } else { showToast(message) }
    }

    /// The focused page on screen, whether its view is embedded in the card or in its own window.
    private func captureSource(in peek: LittleWindowController?) -> (browser: HashBrowser, window: NSWindow, rect: NSRect)? {
        let browser: HashBrowser
        let window: NSWindow
        let host: NSWindow?
        if let peek {
            guard peek.canCapturePage, let b = peek.browser, let w = peek.window else { return nil }
            browser = b
            window = w
            host = b.hostWindow
        } else {
            guard let rt = browsers.visibleRuntime, let w = self.window else { return nil }
            browser = rt.browser
            window = w
            host = rt.hostWindow
        }
        guard browser.isCreated, !browser.isClosed else { return nil }
        guard let rect = pageScreenRect(browser: browser, host: host) else { return nil }
        return (browser, window, rect)
    }

    func pageScreenRect(_ rt: TabRuntime) -> NSRect? {
        pageScreenRect(browser: rt.browser, host: rt.hostWindow)
    }

    private func pageScreenRect(browser: HashBrowser, host: NSWindow?) -> NSRect? {
        let view = host.flatMap { EmbeddedPages.pageViews(of: $0)?.last } ?? browser.containerView
        guard let w = view.window, !view.isHiddenOrHasHiddenAncestor, view.bounds.width > 1, view.bounds.height > 1 else { return nil }
        return w.convertToScreen(view.convert(view.bounds, to: nil))
    }
}
