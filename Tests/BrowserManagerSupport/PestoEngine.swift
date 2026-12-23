// Test double for the bridge only. The test runner compiles the production
// BrowserManager.swift unchanged, without loading Chromium or a browser profile.
import AppKit

public protocol PestoBrowserDelegate: AnyObject {
    func browserDidClose(_ browser: PestoBrowser)
    func browser(_ browser: PestoBrowser, didUpdateDownload download: PestoDownloadInfo)
    func browser(_ browser: PestoBrowser, requestsPermissionForOrigin origin: String, kinds: UInt, completion: @escaping (Bool) -> Void)
    func browser(_ browser: PestoBrowser, didChangeURL url: String)
    func browser(_ browser: PestoBrowser, didChangeTitle title: String)
    func browser(_ browser: PestoBrowser, didChangeLoading loading: Bool, canGoBack: Bool, canGoForward: Bool)
    /// PestoEngine.h's optional browserStartsHidden: (bug-552).
    func browserStartsHidden(_ browser: PestoBrowser) -> Bool
}

extension PestoBrowserDelegate {
    public func browser(_ browser: PestoBrowser, didUpdateDownload download: PestoDownloadInfo) {}
    public func browserStartsHidden(_ browser: PestoBrowser) -> Bool { false }
}
public final class PestoDownloadInfo { public init() {} }

/// PestoEngine.h's media session states (bug-411).
@objc public enum PestoMediaSessionState: Int { case inactive, active, ducking, suspended }

/// The runtime switches BrowserManager's helpers read.
@MainActor
public enum PestoEngineRuntime {
    public static func responds(to _: Selector) -> Bool { false }
    public static var hosting = true
    public static func chromeHosting() -> Bool { hosting }
    public static func supportsSparePages() -> Bool { hosting }
}

@objc public enum PestoLinkWindow: Int { case new, incognito, little }
@objc public enum PestoFindAction: Int { case show, next, previous }
@objc public enum PestoExclusiveAccessNotice: Int { case none, fullscreen, fullscreenPointerLock, pointerLock, keyboardLock, browserFullscreen, extensionFullscreen }

/// `open`: the app subclasses it (WebKitBrowser, faked in AppServices.swift).
@MainActor
open class PestoBrowser {
    /// The canvas before a page's first frame (the real bridge: black while websites are dark); white here.
    public class var pageCanvasColor: NSColor { .white }
    /// The colour between this page and the next (bug-2070); only engines from 159.0.8154.113-3 have it.
    public var handoverColor: String?
    /// Selectors this fake engine answers to, as an Objective-C object would (`setHandoverColor:` for bug-2070).
    public var respondsTo: Set<String> = []
    public func responds(to selector: Selector) -> Bool { respondsTo.contains(NSStringFromSelector(selector)) }
    public weak var delegate: PestoBrowserDelegate?
    public let containerView: NSView
    public var hostWindow: NSWindow?
    public var currentURL: String
    public var currentTitle = ""
    public var isCreated = true
    public var isClosed = false
    public var isEaselCapture = false
    public var isAgent = false
    public var isLoading = false
    public var hasCommittedLoad = true
    public var isInPictureInPicture = false
    /// The real engine's flag has no setter; Pesto moves it by key-value coding when Chromium never did (bug-2210).
    public func setValue(_ value: Any?, forKey key: String) {
        if key == "isInPictureInPicture" { isInPictureInPicture = value as? Bool ?? false }
    }
    public var isPictureInPicturePlaying = false
    public var isCapturingMedia = false
    public var isAudible = false
    public var hasUncontrollableSound = false
    public var reportsMediaSession = false
    /// Chrome's pop-up site setting (bug-357).
    public private(set) var popupsAllowed = false
    public func setPopupsAllowed(_ allowed: Bool) { popupsAllowed = allowed }
    public var hasDevTools = false
    public var closedByPage = false
    public let isIncognito: Bool
    public let profilePath: String?
    public var userInfo: Any?
    public private(set) var closeRequested = false
    public var onClose: (() -> Void)?
    public var replies: [(method: String, params: String, completion: (String?, String?) -> Void)] = []

    public init(frame: NSRect, url: String?, delegate: PestoBrowserDelegate?, incognito: Bool, profilePath: String?) {
        containerView = NSView(frame: frame)
        currentURL = url ?? ""
        self.delegate = delegate
        isIncognito = incognito
        self.profilePath = profilePath
        // As the engine's bridge: a page (not a popup host, which waits for its popup) asks as it is made.
        if url != nil { startedHidden = delegate?.browserStartsHidden(self) ?? false }
    }

    /// Whether the page was made hidden, or a spare it took was hidden before it loaded (browserStartsHidden, bug-552).
    public private(set) var startedHidden = false

    /// The saved back and forward list the page was made with (Pesto.restoreHistory's params).
    public private(set) var restoredHistory: [String: Any]?
    public convenience init(frame: NSRect, url: String, delegate: PestoBrowserDelegate?, incognito: Bool, profilePath: String?,
                            history: [String: Any]?) {
        self.init(frame: frame, url: url, delegate: delegate, incognito: incognito, profilePath: profilePath)
        restoredHistory = history
    }

    /// An extension's page made as a side panel's is, no tab to its extension (bug-265; the page window that stands in
    /// for a popup, bug-1378).
    public static var extensionPageCreated: ((PestoBrowser) -> Void)?
    public private(set) var isExtensionSidePanel = false
    public private(set) weak var duplicatedFrom: PestoBrowser?
    public convenience init(frame: NSRect, url: String, delegate: PestoBrowserDelegate?, incognito: Bool, profilePath: String?,
                            duplicating source: PestoBrowser) {
        self.init(frame: frame, url: url, delegate: delegate, incognito: incognito, profilePath: profilePath)
        duplicatedFrom = source
    }

    public convenience init(frame: NSRect, extensionSidePanelURL url: String, delegate: PestoBrowserDelegate?, profilePath: String?) {
        self.init(frame: frame, url: url, delegate: delegate, incognito: false, profilePath: profilePath)
        isExtensionSidePanel = true
        Self.extensionPageCreated?(self)
    }

    /// A page made ahead for the next tab (SparePages); `takenURL` is what the tab that took it loads.
    public private(set) var isSpare = false
    public private(set) var takenURL: String?
    public convenience init(spareWithFrame frame: NSRect, profilePath: String?) {
        self.init(frame: frame, url: "", delegate: nil, incognito: false, profilePath: profilePath)
        isSpare = true
    }
    public func takeSpare(withURL url: String, history: [String: Any]?) {
        isSpare = false
        startedHidden = delegate?.browserStartsHidden(self) ?? false
        takenURL = url
        currentURL = url
        restoredHistory = history
    }

    public func close() { closeRequested = true; onClose?() }
    /// How many times Pesto asked the page to leave its element full screen (a video's), as Esc does.
    public var exitFullscreenRequests = 0
    public func exitFullscreen() { exitFullscreenRequests += 1 }
    public func finishClose() { isClosed = true; delegate?.browserDidClose(self) }
    /// "show" / "close" / "apply <action>", in the order Pesto asked.
    public var devToolsRequests: [String] = []
    public func showDevTools() { hasDevTools = true; devToolsRequests.append("show") }
    /// The frontend work asked of the next show (a panel, "inspect"); the engine clears it once done.
    public var devToolsAction: String?
    public func applyDevToolsAction() { devToolsRequests.append("apply \(devToolsAction ?? "")"); devToolsAction = nil }
    public func closeDevTools() { hasDevTools = false; devToolsRequests.append("close") }
    private var audioMuted = false
    public func setAudioMuted(_ muted: Bool) { audioMuted = muted }
    public func isAudioMuted() -> Bool { audioMuted }
    /// What BrowserManager gave the engine for a Boost's colours (bug-602).
    public private(set) var boostTint: String?
    public func setBoostTint(_ tint: String?) { boostTint = tint }
    public private(set) var backgroundProbes = 0
    public func probeBackgroundColor() { backgroundProbes += 1 }
    public func setFocused(_ focused: Bool) {}
    public func findText(_ text: String, forward: Bool, matchCase: Bool, findNext: Bool, generation: UUID, quote: Bool) {}
    public func stopFinding(_ clearSelection: Bool) {}
    public private(set) var pictureInPictureRequests = 0
    public private(set) var automaticPictureInPictureRequests = 0
    public func requestPictureInPicture(automatic: Bool) {
        pictureInPictureRequests += 1
        if automatic { automaticPictureInPictureRequests += 1 }
    }
    /// Times Pesto asked the page to take its video out of Picture in Picture.
    public private(set) var pictureInPictureExits = 0
    public func exitPictureInPicture() { pictureInPictureExits += 1; isInPictureInPicture = false }
    public private(set) var pictureInPictureCloses = 0
    public func closePictureInPicture() { pictureInPictureCloses += 1; isInPictureInPicture = false }
    public func togglePictureInPicturePlayback() {}
    public func skipPictureInPicture(by seconds: Double) {}
    public func seekPictureInPicture(to seconds: Double) {}
    /// The page's own protocol events (PageCloseAsk listens for its dialog's).
    public var devToolsEventHandler: ((String, String) -> Void)?
    public private(set) var lastParams = ""
    /// For each `Pesto.autoPictureInPicture` "hidden" Pesto sent: whether the page's view was hidden by then (bug-1044).
    public private(set) var hiddenWhenAskedForCall: [Bool] = []
    public func sendDevToolsMethod(_ method: String, params: String, completion: @escaping (String?, String?) -> Void) {
        lastParams = params
        if method == "Pesto.autoPictureInPicture", params.contains("hidden") { hiddenWhenAskedForCall.append(containerView.isHidden) }
        replies.append((method, params, completion))
    }
    /// Scripts run in the page's own world (a Boost's JavaScript), in order.
    public private(set) var scripts: [String] = []
    public func executeJavaScript(_ script: String) { scripts.append(script) }
    /// Scripts run in the page's DevTools frontend, in order.
    public private(set) var devToolsScripts: [String] = []
    public func executeJavaScript(_ script: String, inDevTools: Bool) {
        if inDevTools { devToolsScripts.append(script) } else { scripts.append(script) }
    }
    public private(set) var lastIsolatedParams = ""
    /// Every isolated-world evaluation's params, in order.
    public private(set) var isolatedParams: [String] = []
    /// Recorded as "<world>:Runtime.evaluate".
    public func evaluate(inIsolatedWorld world: String, params: String, completion: @escaping (String?, String?) -> Void) {
        lastIsolatedParams = params
        isolatedParams.append(params)
        replies.append(("\(world):Runtime.evaluate", params, completion))
    }
    public var guardedEvaluations: [() -> Bool] = []
    public func evaluate(inIsolatedWorld world: String, params: String, ifCurrent: @escaping () -> Bool,
                         completion: @escaping (String?, String?) -> Void) {
        guardedEvaluations.append { [weak self] in
            guard let self, ifCurrent() else { completion(nil, "retired evaluation"); return false }
            self.evaluate(inIsolatedWorld: world, params: params, completion: completion)
            return true
        }
    }
    public func hasPending(_ method: String) -> Bool { replies.contains { $0.method == method } }
    public func reply(to method: String, with result: String?) {
        guard let index = replies.firstIndex(where: { $0.method == method }) else { fatalError("No pending \(method)") }
        replies.remove(at: index).completion(result, nil)
    }
    /// Answers with a protocol error, as Chromium does for a method it doesn't have.
    public func fail(_ method: String, with error: String) {
        guard let index = replies.firstIndex(where: { $0.method == method }) else { fatalError("No pending \(method)") }
        replies.remove(at: index).completion(nil, error)
    }
    /// Main-frame navigations started: each setLoading(true) is one; a frame's load (setFrameLoading) isn't.
    public var navigationStarts = 0
    public func setLoading(_ loading: Bool) {
        if loading { navigationStarts += 1 }
        isLoading = loading
        delegate?.browser(self, didChangeLoading: loading, canGoBack: false, canGoForward: false)
    }
    /// A frame of the page loading (an ad, a widget): WebContents::IsLoading() turns with it, but no main-frame
    /// navigation starts.
    public func setFrameLoading(_ loading: Bool) {
        isLoading = loading
        delegate?.browser(self, didChangeLoading: loading, canGoBack: false, canGoForward: false)
    }
    /// Addresses Pesto asked to load, in order.
    public private(set) var loads: [String] = []
    public func loadURL(_ url: String) { loads.append(url) }
    public func navigate(to url: String) {
        currentURL = url
        delegate?.browser(self, didChangeURL: url)
    }
}
