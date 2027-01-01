import AppKit
import HashEngine

/// What a window hands the page commands that both kinds of window run (bug-333): the page in front
/// (a browser window's open tab, or a Little Window's or Peek's own page), the window that holds it
/// and that window's toast.
@MainActor
protocol PageCommandHost: AnyObject {
    var commandBrowser: HashBrowser? { get }
    /// The page's address and title; nil when the window shows no page.
    var commandPage: (url: String, title: String)? { get }
    var commandWindow: NSWindow? { get }
    /// Where the page sits on screen: Share's list hangs from its top centre.
    var commandPageScreenRect: NSRect? { get }
    /// The page's colour as its toolbar takes it (a CSS hex), for Capture in Portrait Mode's Use Website Color.
    var commandPageColor: String? { get }
    func showCommandToast(_ message: ToastMessage, action: HashToast.Action?)
}

/// Share…, Copy URL as Quote, Save Page As, the two page captures and Jump to Selection, on the
/// page of the window in front. A Little Window in front runs them on its own page, not on the tab
/// of the browser window behind it (bug-333).
@MainActor
enum PageCommands {
    /// File ▸ Share…'s list, kept while it is open.
    private static var sharePicker: NSSharingServicePicker?

    /// File ▸ Share… (bug-279): the system's whole share list for the page in front (Arc's has
    /// Add to Reading List, AirDrop, Mail, Notes, Copy, Edit Extensions…), hanging from the top
    /// centre of the page as Arc 1.172.1 shows it.
    static func share(_ host: PageCommandHost) {
        guard let url = host.commandPage.flatMap({ SerializedURL.parse($0.url) }),
              let window = host.commandWindow, let content = window.contentView else { return }
        let page = host.commandPageScreenRect.map { content.convert(window.convertFromScreen($0), from: nil) } ?? content.bounds
        let top = content.isFlipped ? page.minY : page.maxY
        let anchor = NSRect(x: page.midX - 1, y: content.isFlipped ? top : top - 1, width: 2, height: 1)
        let picker = NSSharingServicePicker(items: [url])
        sharePicker = picker
        picker.show(relativeTo: anchor, of: content, preferredEdge: content.isFlipped ? .maxY : .minY)
    }

    /// Arc's Edit ▸ Copy URL as Quote (⌃⇧⌘C): the page's selection in quotes with a link that
    /// scrolls to it (CleanURL.quote; Arc's own link goes through arc.net).
    static func copyURLAsQuote(_ host: PageCommandHost) {
        guard let b = host.commandBrowser, let url = host.commandPage?.url else { return }
        b.sendDevToolsMethod("Runtime.evaluate", params: #"{"expression":"getSelection().toString()","returnByValue":true}"#) { [weak host] result, _ in
            MainActor.assumeIsolated {
                let value = result.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
                let text = (value?["result"] as? [String: Any])?["value"] as? String ?? ""
                guard let quote = CleanURL.quote(text, url: url) else { host?.showCommandToast(.selectText, action: nil); return }
                AppDelegate.copy(quote)
                host?.showCommandToast(.copiedQuote, action: nil)
            }
        }
    }

    /// Arc's File ▸ Save Page As (⇧⌘S): Chrome's two formats, a single-file web archive or the
    /// page's HTML. A PDF is saved as itself, downloaded from its address, as Arc does (bug-1699).
    static func savePageAs(_ host: PageCommandHost) {
        guard let b = host.commandBrowser, host.commandPage != nil else { return }
        b.sendDevToolsMethod(SavePageAs.probe.method, params: SavePageAs.probe.params) { [weak host, weak b] result, _ in
            MainActor.assumeIsolated {
                guard let host, let b else { return }
                let type = SavePageAs.contentType(fromProbeReply: result)
                switch SavePageAs.action(contentType: type) {
                case .downloadDocument:
                    HashLog.note("save page as: \(type ?? "?") downloads itself")
                    b.sendDevToolsMethod(SavePageAs.download.method, params: SavePageAs.download.params) { _, error in
                        guard let error else { return }
                        NSLog("Hash: save PDF failed: %@", error)
                        MainActor.assumeIsolated { host.showCommandToast(.pageNotSaved, action: nil) }
                    }
                case .chooseFormat:
                    chooseFormatAndSave(host, b)
                }
            }
        }
    }

    private static func chooseFormatAndSave(_ host: PageCommandHost, _ b: HashBrowser) {
        guard let window = host.commandWindow, let page = host.commandPage else { return }
        SavePageFormat.choose(title: page.title, over: window) { [weak host] selected, dest in
            let request = selected.request
            b.sendDevToolsMethod(request.method, params: request.params) { result, error in
                MainActor.assumeIsolated {
                    let o = result.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
                    let text = selected == .singleFile ? o?["data"] as? String : (o?["result"] as? [String: Any])?["value"] as? String
                    guard let text, (try? Data(text.utf8).write(to: dest, options: .atomic)) != nil else {
                        NSLog("Hash: save page failed: %@", error ?? "no data")
                        host?.showCommandToast(.pageNotSaved, action: nil)
                        return
                    }
                    host?.showCommandToast(.pageSaved, action: nil)
                }
            }
        }
    }

    /// Arc's "Capture the full page": the whole document, beyond the viewport, as a PNG.
    static func captureFullPage(_ host: PageCommandHost) {
        guard let b = host.commandBrowser else { return }
        host.showCommandToast(.capturing, action: nil)
        b.captureWholePage { [weak host] taken, error in
            // As Arc does with a capture: the image goes on the clipboard with the shutter sound, and the toast's Save puts it
            // in a file. Finder stays where it is (bug-90).
            CapturePixels.png(ofWholePage: taken) { png in
                guard let host else { return }
                guard let png else {
                    NSLog("Hash: capture failed: %@", error ?? "no data")
                    host.showCommandToast(.captureFailed, action: nil)
                    return
                }
                deliverCapture(host, png)
            }
        }
    }

    /// Arc's Capture in Portrait Mode (bug-1295): the visible page, as laid out in the window, in Arc's popover
    /// (PortraitCapturePopover), hung off the page's left edge as Arc 1.176.1 does from File ▸ Capture in Portrait
    /// Mode, or under `anchor` (a button). Its button copies the framed image with the shutter sound and the toast.
    /// Set by the Developer button's list just before it asks for the capture, so the popover hangs under that button; File ▸ Capture in Portrait Mode leaves it nil (the page's left edge).
    static var nextPortraitAnchor: (view: NSView, rect: NSRect, edge: NSRectEdge)?

    static func capturePortrait(_ host: PageCommandHost, anchor: (view: NSView, rect: NSRect, edge: NSRectEdge)? = nil) {
        let anchor = anchor ?? nextPortraitAnchor
        nextPortraitAnchor = nil
        guard let b = host.commandBrowser, let window = host.commandWindow, let content = window.contentView else { return }
        if PortraitCapturePopover.shared.isShown { PortraitCapturePopover.shared.close(); return }
        let siteColor = PortraitCapture.parseColor(host.commandPageColor)
        b.captureScreenshot(params: #"{"format":"png"}"#) { [weak host, weak window] shot, error in
            MainActor.assumeIsolated {
                guard let host, let window, window.isVisible else { return }
                guard let shot, let o = try? JSONSerialization.jsonObject(with: Data(shot.utf8)) as? [String: Any],
                      let b64 = o["data"] as? String, let png = Data(base64Encoded: b64), let page = NSImage(data: png),
                      page.size.width > 0, page.size.height > 0 else {
                    NSLog("Hash: portrait capture failed: %@", error ?? "no data")
                    host.showCommandToast(.captureFailed, action: nil)
                    return
                }
                let pageRect = host.commandPageScreenRect.map { content.convert(window.convertFromScreen($0), from: nil) } ?? content.bounds
                let place = anchor.flatMap { $0.view.window === window ? $0 : nil } ?? (content, pageRect, .minX)
                let source = PortraitCapturePopover.Source(page: page, siteColor: siteColor, wallpaper: desktopPicture(for: window))
                PortraitCapturePopover.shared.show(relativeTo: place.rect, of: place.view, edge: place.edge, source: source) { [weak host] png, size in
                    guard let host else { return }
                    HashLog.note("portrait capture copied \(Int(size.width))x\(Int(size.height))")
                    deliverCapture(host, png)
                }
            }
        }
    }

    /// The window's screen's desktop picture, for Use Desktop Wallpaper; nil when macOS gives none it can draw.
    private static func desktopPicture(for window: NSWindow) -> NSImage? {
        guard let screen = window.screen ?? NSScreen.main, let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue,
              let image = NSImage(contentsOf: url), image.size.width > 0 else { return nil }
        return image
    }

    /// Arc's (and Chrome's) Edit ▸ Find ▸ Jump to Selection (⌘J): the page scrolls its selection into view.
    static func jumpToSelection(_ browser: HashBrowser?) {
        browser?.executeJavaScript("(()=>{const s=getSelection();if(!s.rangeCount)return;const n=s.getRangeAt(0).startContainer;"
            + "(n.nodeType===1?n:n.parentElement)?.scrollIntoView({block:'center'});})()")
    }

    /// The clipboard, the shutter and the toast with Save, for every page capture.
    private static func deliverCapture(_ host: PageCommandHost, _ png: Data) {
        copyCapture(png)
        CaptureSound.play()
        host.showCommandToast(.screenshotCopied, action: HashToast.Action("Save") { [weak host] in host.map { saveCapture(png, host: $0) } })
    }

    static func copyCapture(_ png: Data) {
        let pasteboard = AppDelegate.pasteboard
        pasteboard.declareTypes([.png], owner: nil)
        pasteboard.setData(png, forType: .png)
        if let image = NSBitmapImageRep(data: png), WholePageShots.copiesTIFF(width: image.pixelsWide, height: image.pixelsHigh),
           let tiff = NSImage(data: png)?.tiffRepresentation {
            pasteboard.addTypes([.tiff], owner: nil)
            pasteboard.setData(tiff, forType: .tiff)
        }
    }

    /// Where the page's downloads go, by the same rules: the profile's folder, or wherever Settings has them ask. `saved` comes
    /// first, then the toast, `after` seconds from now.
    static func saveCapture(_ png: Data, host: PageCommandHost, after delay: Double = 0, saved: @escaping @MainActor () -> Void = {}) {
        let browser = host.commandBrowser, profile = browser.flatMap { $0.isIncognito ? nil : $0.profilePath }, started = Date()
        DownloadDestinations.destination(profilePath: profile, suggestedName: captureFileName()) { [weak host] url in
            guard let url else { return }
            do {
                try png.write(to: url, options: .atomic)
            } catch {
                NSLog("Hash: saving a capture failed: %@", error.localizedDescription)
                host?.showCommandToast(.captureNotSaved, action: nil)
                return
            }
            if let browser {
                let directory = browser.profilePath.map { ($0 as NSString).lastPathComponent }
                _ = DownloadHistory.shared.add(path: url.path, profile: directory ?? "Default", incognito: browser.isIncognito)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay - Date().timeIntervalSince(started))) {
                saved()
                host?.showCommandToast(.screenshotSaved(in: url.deletingLastPathComponent().lastPathComponent), action: HashToast.Action("Show") {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                })
            }
        }
    }

    static func captureFileName() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "Hash Capture \(f.string(from: Date())).png"
    }
}

/// Save Page As's Format pop-up (Chrome's "Web Page, Single File" and "Web Page, HTML Only");
/// switching it swaps the name's extension.
@MainActor
private final class SavePageFormat: NSObject {
    let view: NSView
    private let popup = NSPopUpButton(frame: .zero, pullsDown: false)
    private weak var panel: NSSavePanel?
    var selected: PageExportFormat { popup.indexOfSelectedItem == 0 ? .singleFile : .htmlOnly }

    static func choose(title: String, over window: NSWindow, completion: @escaping (PageExportFormat, URL) -> Void) {
        // A test supplies the sheet's answer inside its own data folder.
        let env = ProcessInfo.processInfo.environment
        if env["HASH_TEST_SAVE_PAGE_HTML"] == "1", env["HASH_DATA_DIR"]?.isEmpty == false {
            completion(.htmlOnly, AppPaths.file("saved-page.html"))
            return
        }
        let panel = NSSavePanel()
        let format = SavePageFormat(panel: panel)
        panel.accessoryView = format.view
        let base = title.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        panel.nameFieldStringValue = (base.isEmpty ? "Page" : base) + ".mhtml"
        panel.canCreateDirectories = true
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let dest = panel.url else { return }
            completion(format.selected, dest)
        }
    }

    init(panel: NSSavePanel) {
        self.panel = panel
        let label = NSTextField(labelWithString: "Format:")
        popup.addItems(withTitles: ["Web Page, Single File", "Web Page, HTML Only"])
        let row = NSStackView(views: [label, popup])
        row.edgeInsets = NSEdgeInsets(top: 10, left: 20, bottom: 10, right: 20)
        view = row
        super.init()
        popup.target = self
        popup.action = #selector(changed)
    }

    @objc private func changed() {
        guard let panel else { return }
        let name = (panel.nameFieldStringValue as NSString).deletingPathExtension
        panel.nameFieldStringValue = name + (selected == .singleFile ? ".mhtml" : ".html")
    }
}

extension MainWindowController: PageCommandHost {
    var commandBrowser: HashBrowser? { currentBrowser }
    var commandPage: (url: String, title: String)? {
        guard let item = selectedTabID.flatMap({ store.item($0) }), let tab = item.tab else { return nil }
        return (tab.url, item.displayTitle)
    }
    var commandWindow: NSWindow? { window }
    var commandPageScreenRect: NSRect? { browsers.visibleRuntime.flatMap(pageScreenRect) }
    var commandPageColor: String? { browsers.visibleRuntime?.themeColor }
    func showCommandToast(_ message: ToastMessage, action: HashToast.Action?) { showToast(message, action: action) }
}

extension LittleWindowController: PageCommandHost {
    var commandBrowser: HashBrowser? { browser }
    var commandPage: (url: String, title: String)? {
        hasPage ? (currentURL, browser?.currentTitle ?? state.title) : nil
    }
    var commandWindow: NSWindow? { window }
    var commandPageScreenRect: NSRect? {
        guard let view = browser?.containerView, let w = view.window, w === window, !view.isHiddenOrHasHiddenAncestor else { return nil }
        return w.convertToScreen(view.convert(view.bounds, to: nil))
    }
    var commandPageColor: String? { state.themeColor }
    func showCommandToast(_ message: ToastMessage, action: HashToast.Action?) { showToast(message, action: action) }
}
