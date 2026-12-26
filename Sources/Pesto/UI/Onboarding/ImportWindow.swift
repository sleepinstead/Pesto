import AppKit

/// The import, over a browser window, or the welcome, a window of its own.
@MainActor
final class ImportController {
    private let model: ImportFlowModel
    let window: NSWindow
    /// What the import is drawn in; nil for the welcome's own window.
    var cardWindow: BrowserCardWindow? { window as? BrowserCardWindow }
    private var observer: NSObjectProtocol?

    init(store: SidebarStore, favicons: FaviconCache, mode: ImportMode, onFinish: @escaping (ImportOutcome) -> Void, onClosed: @escaping () -> Void) {
        var close: () -> Void = {}, finish: (ImportOutcome) -> Void = { _ in }
        model = ImportFlowModel(store: store, favicons: favicons, mode: mode, onClose: { close() }, onFinish: { finish($0) })
        if mode.isWelcome {
            let setup = SetupWindow(model, closed: onClosed)
            window = setup
            // The browser window comes up under it, and it fades. For a restart it stays until Pesto is gone.
            finish = { [weak setup] outcome in
                onFinish(outcome)
                if !outcome.restart { setup?.fade() }
            }
        } else {
            let card = BrowserCardWindow(card: ImportStageView(model: model), title: "Import", covers: true) { CGRect(origin: .zero, size: $0) }
            card.closed = onClosed
            window = card
            finish = { [weak card] outcome in
                card?.close()
                onFinish(outcome)
            }
        }
        close = { [weak window] in window?.close() }
        // Back from System Settings, where Full Disk Access is turned on.
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak model] _ in
            MainActor.assumeIsolated { model?.recheckFullDiskAccess() }
        }
    }
    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    func show(over browser: NSWindow?) {
        if let card = cardWindow {
            guard let browser else { return }
            card.place(over: browser)
            card.comeUp()
        } else {
            window.centerOnTestScreen()
            // A background test copy (PESTO_TEST_BACKGROUND) never comes to the front.
            guard !HitchMonitor.background else { return window.orderBack(nil) }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// In front again (a Dock click during the first launch).
    func raise() {
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }

    /// Up over `browser`, and in the way of what is under it.
    func covers(_ browser: NSWindow?) -> Bool { cardWindow?.isUp == true && cardWindow?.browser === browser }
    /// Put away for what is asked under it; false when it stays (an import under way).
    func giveWay() -> Bool {
        guard model.closesNow else { return false }
        window.close()
        return true
    }
}
