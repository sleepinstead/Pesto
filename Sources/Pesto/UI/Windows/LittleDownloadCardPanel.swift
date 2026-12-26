import AppKit
import PestoEngine

/// Little Arc's download card (bug-1928, PestoCore LittleDownloadCard): a download this Little Window's page started shows
/// over the page's bottom left corner as Library ▸ Downloads' row on a dark card, Arc's progress badge, its name, how far
/// it has got and, under the pointer, the ✕ that cancels it; it goes when the download ends. A panel of its own over
/// the page, as the find bar is (LittleFindBar): the page is a window of its own above this window's views.
@MainActor
final class LittleDownloadCardPanel {
    private var state = LittleDownloadCard()
    private var panel: NSPanel?
    private var row: DownloadsTrayRowView?
    private var ticker: Timer?
    /// Fading out.
    private var leaves = false
    private let window: () -> NSWindow?
    /// The page's area on screen.
    private let pageArea: () -> NSRect?

    init(window: @escaping () -> NSWindow?, page: @escaping () -> NSRect?) {
        self.window = window
        self.pageArea = page
    }

    /// A report on one of this page's downloads, after the browser window has listed it (DownloadHistory).
    func report(_ download: PestoDownloadInfo) {
        let live = DownloadHistory.shared.live.first { $0.id == download.identifier }
        // A download that ended has no live row that runs (finished ones become files, the others are marked).
        let running = download.state == .inProgress && live?.running != false
        state.report(download.identifier, running: running)
        refresh()
    }

    /// The page moved or changed size.
    func refit() {
        guard let panel, panel.isVisible else { return }
        guard let page = pageArea(), let frame = LittleDownloadCard.frame(page: page) else { panel.orderOut(nil); return }
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    /// The window closes, or its page goes to the browser window.
    func close() {
        ticker?.invalidate()
        ticker = nil
        state = LittleDownloadCard()
        putAway()
    }

    private func refresh() {
        guard let id = state.shown, let live = DownloadHistory.shared.live.first(where: { $0.id == id }),
              let window = window(), let page = pageArea(), let frame = LittleDownloadCard.frame(page: page) else {
            hide()
            return
        }
        let panel = self.panel ?? makePanel()
        row?.show(.live(live))
        if !panel.hangs(on: window) { window.addChildWindow(panel, ordered: .above) }
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if leaves || !panel.isVisible {
            if !panel.isVisible { panel.alphaValue = 0; panel.orderFront(nil) }
            leaves = false
            fade(panel, to: 1)
        }
        // "38s" counts down between Chromium's reports, as the downloads list's does.
        if ticker == nil {
            ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.row?.now = Date() }
            }
        }
    }

    private func hide() {
        ticker?.invalidate()
        ticker = nil
        guard let panel, panel.isVisible, !leaves else { return }
        leaves = true
        fade(panel, to: 0) { [weak self] in if self?.leaves == true { self?.putAway() } }
    }

    private func putAway() {
        leaves = false
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    private func fade(_ panel: NSPanel, to alpha: CGFloat, done: @escaping () -> Void = {}) {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.15
            panel.animator().alphaValue = alpha
        }, completionHandler: { MainActor.assumeIsolated(done) })
    }

    private func makePanel() -> NSPanel {
        let size = LittleDownloadCard.size
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isReleasedWhenClosed = false
        p.becomesKeyOnlyIfNeeded = true
        p.animationBehavior = .none
        // Dark on every page, as Arc's.
        let card = NSView(frame: NSRect(origin: .zero, size: size))
        card.appearance = NSAppearance(named: .darkAqua)
        card.wantsLayer = true
        let ground = GlassGround(corner: LittleDownloadCard.corner)
        ground.frame = card.bounds
        ground.autoresizingMask = [.width, .height]
        card.addSubview(ground)
        card.autoresizingMask = [.width, .height]
        let row = DownloadsTrayRowView(badgeSide: LittleDownloadCard.badge, cancelOnHover: true)
        var colors = SidebarColors()
        colors.isDark = true
        row.colors = colors
        // The downloads list's row, its 40 pt picture centred in the card's height.
        let rowHeight = DownloadsTrayRow.height(thumbnail: DownloadsTrayMetrics.thumbnail)
        row.frame = NSRect(x: 0, y: (size.height - rowHeight) / 2, width: size.width, height: rowHeight)
        row.autoresizingMask = [.width, .minYMargin, .maxYMargin]
        card.addSubview(row)
        p.contentView = card
        panel = p
        self.row = row
        return p
    }

    // MARK: Tests
}
