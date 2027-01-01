import AppKit
import HashEngine

@MainActor
final class MainWindowController: NSWindowController {
    let browsers = CaptureTestBrowsers()
    var captureOverlay: CaptureOverlay?
    var captureRequest: (id: UUID, window: NSWindow)?
    var onCaptureFinished: ((CaptureOverlay.Action?, Data?) -> Void)?

    var toasts: [String] = []
    func showToast(_ message: ToastMessage) { toasts.append(message.text) }

    var captureAsks = false
    func captureSaving(_ host: AnyObject) -> (asks: Bool, button: NSPoint?) { (captureAsks, nil) }

    func captureFinished(_ action: CaptureOverlay.Action?, _ png: Data?, in peek: LittleWindowController? = nil,
                         from: (browser: HashBrowser, rect: CGRect, page: CGSize)? = nil) {
        captureOverlay = nil
        onCaptureFinished?(action, png)
    }
}

@MainActor
final class LittleWindowController: NSWindowController {
    var browser: HashBrowser?
    weak var peekParent: MainWindowController?
    weak var captureHost: MainWindowController?
    weak var activeCaptureHost: MainWindowController?
    var isPeek = true
    var isCard = false
    var hasPage = true
    var isParked = false
    var closingPeek = false

    var toasts: [String] = []
    func showToast(_ message: ToastMessage) { toasts.append(message.text) }
}

@MainActor
final class CaptureTestBrowsers {
    var visibleRuntime: TabRuntime?
}

@MainActor
final class TabRuntime {
    let browser: HashBrowser
    var hostWindow: NSWindow?

    init(browser: HashBrowser) { self.browser = browser }
}

enum EmbeddedPages {
    static func pageViews(of window: NSWindow) -> [NSView]? { window.contentView?.subviews }
}
