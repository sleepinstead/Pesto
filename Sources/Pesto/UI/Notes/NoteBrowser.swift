import AppKit
import PestoEngine

/// A note's page (PestoCore Note), a PestoBrowser drawing its own view as an Easel does, so tabs, split view and the sidebar
/// treat it as any page.
final class NoteBrowser: PestoBrowser, NativePage {
    nonisolated func owns(_ url: String) -> Bool { url == address }

    private let address: String
    private let page: NotePageView
    private var closed = false
    private var zoom = 0.0

    override convenience init(frame: NSRect, url: String?, delegate: PestoBrowserDelegate?) {
        self.init(frame: frame, url: url, delegate: delegate, incognito: false, profilePath: nil)
    }

    override convenience init(frame: NSRect, url: String?, delegate: PestoBrowserDelegate?, incognito: Bool) {
        self.init(frame: frame, url: url, delegate: delegate, incognito: incognito, profilePath: nil)
    }

    override init(frame: NSRect, url: String?, delegate: PestoBrowserDelegate?, incognito: Bool, profilePath: String?) {
        address = url ?? ""
        let id = url.flatMap(Note.id(fromURL:)) ?? UUID()
        page = MainActor.assumeIsolated { NotePageView(document: NoteFiles.document(id), frame: frame) }
        super.init()
        self.delegate = delegate
        MainActor.assumeIsolated {
            page.document.views.add(self)
            page.onAppearanceChange = { [weak self] in self?.probeBackgroundColor() }
        }
        // Like a page, it reports its address and title a turn later, once the tab holds it.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.closed else { return }
            let title = self.currentTitle
            self.delegate?.browser(self, didChangeURL: self.address)
            self.delegate?.browser(self, didChangeTitle: title)
            self.delegate?.browser?(self, didChangeCommittedLoad: true)
            self.delegate?.browser(self, didChangeLoading: false, canGoBack: false, canGoForward: false)
            self.delegate?.browser(self, didFinishLoadingURL: self.address, title: title, statusCode: 200)
            self.probeBackgroundColor()
        }
    }

    @MainActor func titleChanged(_ title: String) { if !closed { delegate?.browser(self, didChangeTitle: title) } }

    override var containerView: NSView { page }
    override var hostWindow: NSWindow? { nil }
    override var currentURL: String { address }
    override var currentTitle: String { MainActor.assumeIsolated { page.document.title } }
    override var isLoading: Bool { false }
    override var hasCommittedLoad: Bool { true }
    override var canGoBack: Bool { false }
    override var canGoForward: Bool { false }
    override var isCreated: Bool { !closed }
    override var isClosed: Bool { closed }
    override var hasDevTools: Bool { false }

    /// View ▸ Zoom In, Zoom Out and Actual Size, in the steps a web page takes.
    override func zoomLevel() -> Double { zoom }
    override func setZoomLevel(_ level: Double) {
        zoom = level
        MainActor.assumeIsolated { page.scale = CGFloat(pow(1.2, level)) }
    }

    /// Another address typed into a note's tab goes to a page of its own.
    override func loadURL(_ url: String) {
        guard url != address else { return }
        _ = delegate?.browser?(self, handsOffNavigationToURL: url, method: "GET")
    }
    override func reload() {}
    override func reloadIgnoringCache() {}
    override func stopLoading() {}
    override func goBack() {}
    override func goForward() {}
    override func setFocused(_ focused: Bool) { MainActor.assumeIsolated { if focused { page.focus() } } }
    override func probeBackgroundColor() {
        let color = MainActor.assumeIsolated { NotePageView.pageHex }
        delegate?.browser?(self, didReportBackgroundColor: color)
        delegate?.browser(self, didReportThemeColor: color)
    }
    override func executeJavaScript(_ script: String) {}
    override func evaluate(inIsolatedWorld world: String, params: String, completion: @escaping (String?, String?) -> Void) {
        DispatchQueue.main.async { completion(nil, "a note has no page") }
    }
    override func sendDevToolsMethod(_ method: String, params: String, completion: @escaping (String?, String?) -> Void) {
        DispatchQueue.main.async { completion(nil, "\(method): a note has no page") }
    }
    override func sslStatus() -> PestoSSLStatus? { nil }
    override func notifyMoveOrResizeStarted() {}
    override func print() { MainActor.assumeIsolated { page.printNote() } }

    // MARK: Find

    override func findText(_ text: String, forward: Bool, matchCase: Bool, findNext: Bool, generation: UUID, quote: Bool) {
        let (count, active) = MainActor.assumeIsolated { page.find(text, forward: forward, matchCase: matchCase, generation: generation) }
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.closed else { return }
            self.delegate?.browser?(self, didFindMatches: count, activeMatch: active, generation: generation, quote: quote,
                                    identifier: 0, finalUpdate: true)
        }
    }
    override func stopFinding(_ clearSelection: Bool) { MainActor.assumeIsolated { page.stopFinding() } }

    override func close() {
        guard !closed else { return }
        closed = true
        MainActor.assumeIsolated {
            page.document.views.remove(self)
            page.document.saveNow()
            page.removeFromSuperview()
        }
        DispatchQueue.main.async { [self] in delegate?.browserDidClose(self) }
    }

    /// File ▸ New Note and links in notes, wired at launch.
    @MainActor static func register(_ app: AppDelegate) {
        PageEngines.isNativePage = NativeAddress.isNative
        PageEngines.nativePage = { frame, url, delegate, _, _ in
            Note.id(fromURL: url) == nil ? nil : NoteBrowser(frame: frame, url: url, delegate: delegate)
        }
        NoteFiles.openURL = { [weak app] url in
            guard let app else { return }
            _ = app.useNormalWindow()
            _ = app.store.createTab(url: url, select: true)
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { NoteFiles.saveAll() }
        }
    }
}

/// The note's text on the page: a column down the middle, its first line drawn as the title.
@MainActor
final class NotePageView: NSView {
    let document: NoteDocument
    var onAppearanceChange: (() -> Void)?
    private let scroll = NSScrollView()
    private let text: NoteTextView
    private var appearanceWatch: NSKeyValueObservation?
    private var search: (generation: UUID, active: Int?)?

    /// Zooming one tab zooms the note in every tab: they share its text.
    var scale: CGFloat {
        get { document.scale }
        set { document.scale = newValue; needsLayout = true }
    }

    static var isDark: Bool { NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
    static var pageHex: String { isDark ? "#171717" : "#FFFFFF" }
    private static var pageColor: NSColor { NSColor(hex: pageHex) }

    init(document: NoteDocument, frame: NSRect) {
        self.document = document
        let layout = NSLayoutManager()
        document.storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: frame.width, height: .greatestFiniteMagnitude))
        layout.addTextContainer(container)
        text = NoteTextView(frame: NSRect(origin: .zero, size: frame.size), textContainer: container)
        super.init(frame: frame)
        wantsLayer = true
        text.delegate = document
        text.isRichText = false
        text.allowsUndo = true
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        text.typingAttributes = document.attributes(title: document.storage.length == 0)
        text.setAccessibilityLabel("Note")
        // No AI: macOS's Writing Tools and inline predictions stay out of notes.
        if #available(macOS 15, *) { text.writingToolsBehavior = .none }
        if #available(macOS 14, *) { text.inlinePredictionType = .no }
        scroll.documentView = text
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.frame = bounds
        scroll.autoresizingMask = [.width, .height]
        addSubview(scroll)
        applyAppearance()
        // The window keeps an appearance of its own; the page follows View ▸ Appearance, as websites do.
        appearanceWatch = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.applyAppearance(); self?.onAppearanceChange?() }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// The page went: its layout leaves the text it shares.
    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        text.needsDisplay = true
    }

    private func applyAppearance() {
        appearance = NSAppearance(named: Self.isDark ? .darkAqua : .aqua)
        layer?.backgroundColor = Self.pageColor.cgColor
        scroll.backgroundColor = Self.pageColor
        text.backgroundColor = Self.pageColor
        text.needsDisplay = true
    }

    override func layout() {
        super.layout()
        let width = scroll.contentSize.width
        let inset = NSSize(width: Note.sideMargin(pageWidth: width, scale: scale), height: 56)
        if text.textContainerInset != inset { text.textContainerInset = inset }
        // Set here, not by widthTracksTextView: that sizes it before the new margins are in, and the text view then moved
        // the text to the page's left edge (a split, Focus Mode).
        let column = NSSize(width: max(1, width - 2 * inset.width), height: .greatestFiniteMagnitude)
        if let container = text.textContainer, container.size != column { container.size = column }
        text.minSize = NSSize(width: 0, height: scroll.contentSize.height)
    }

    /// Where the text starts and ends across the page.
    var textColumn: ClosedRange<CGFloat> {
        let start = text.textContainerOrigin.x
        return start...(start + (text.textContainer?.size.width ?? 0))
    }

    func focus() { window?.makeFirstResponder(text) }

    func printNote() {
        guard let window else { return }
        NSPrintOperation(view: text).runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }

    // MARK: Find

    /// How many matches there are and which one is shown, from 1 (0 for none), as Chromium reports them.
    func find(_ query: String, forward: Bool, matchCase: Bool, generation: UUID) -> (count: Int, active: Int) {
        let found = Note.matches(of: query, in: document.storage.string, matchCase: matchCase)
        let before = search?.generation == generation ? search?.active : nil
        let active = Note.nextMatch(from: before, forward: forward, among: found, caret: text.selectedRange().location)
        search = (generation, active)
        clearHighlights()
        for (i, range) in found.enumerated() {
            let color = NSColor.findHighlightColor.withAlphaComponent(i == active ? 1 : 0.35)
            text.layoutManager?.addTemporaryAttribute(.backgroundColor, value: color, forCharacterRange: range)
            if i == active { text.layoutManager?.addTemporaryAttribute(.foregroundColor, value: NSColor.black, forCharacterRange: range) }
        }
        if let active { text.scrollRangeToVisible(found[active]) }
        return (found.count, active.map { $0 + 1 } ?? 0)
    }

    func stopFinding() {
        search = nil
        clearHighlights()
    }

    private func clearHighlights() {
        let all = NSRange(location: 0, length: document.storage.length)
        for key in [NSAttributedString.Key.backgroundColor, .foregroundColor] {
            text.layoutManager?.removeTemporaryAttribute(key, forCharacterRange: all)
        }
    }
}

private final class NoteTextView: NSTextView {
    /// The empty page says what it is, where the title will be.
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, let document = delegate as? NoteDocument else { return }
        var attributes = document.attributes(title: true)
        attributes[.foregroundColor] = NSColor.placeholderTextColor
        let padding = textContainer?.lineFragmentPadding ?? 0
        ("Title" as NSString).draw(at: NSPoint(x: textContainerInset.width + padding, y: textContainerInset.height), withAttributes: attributes)
    }

    override func didChangeText() {
        super.didChangeText()
        // The placeholder goes with the first letter and comes back with the last.
        if string.count <= 1 { needsDisplay = true }
    }
}
