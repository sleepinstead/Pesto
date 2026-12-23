// PestoEngine: the Objective-C surface Swift uses to drive Chromium, implemented inside Chrome's own framework
// (engine/chromium/pesto/bridge, docs/chromium-engine.md).
// Everything here runs on the main thread.
#import <Cocoa/Cocoa.h>

// The classes are exported from Chrome's framework, which hides everything else.
#define PESTO_EXPORT __attribute__((visibility("default")))
// Chrome's framework needs NSApp to be its BrowserCrApplication.
#ifndef PESTO_APPLICATION_SUPERCLASS
#define PESTO_APPLICATION_SUPERCLASS NSApplication
#endif

NS_ASSUME_NONNULL_BEGIN

@class PestoBrowser;

/// Chrome's notice for a page's full screen or locks (its ExclusiveAccessBubbleType, which Chrome hangs on a window
/// Pesto's pages never show): Pesto shows it over the page.
typedef NS_ENUM(NSInteger, PestoExclusiveAccessNotice) {
    PestoExclusiveAccessNoticeNone = 0,
    PestoExclusiveAccessNoticeFullscreen = 1,             // a page's full screen: press Esc to leave
    PestoExclusiveAccessNoticeFullscreenPointerLock = 2,  // the pointer locked in full screen
    PestoExclusiveAccessNoticePointerLock = 3,            // the pointer locked: press Esc to show it
    PestoExclusiveAccessNoticeKeyboardLock = 4,           // full screen under a keyboard lock: press and hold Esc
    PestoExclusiveAccessNoticeBrowserFullscreen = 5,      // the browser's own full screen (not Pesto's)
    PestoExclusiveAccessNoticeExtensionFullscreen = 6,    // an extension's full screen
};

typedef NS_ENUM(NSInteger, PestoFindAction) {
    PestoFindActionShow = 0,
    PestoFindActionNext = 1,
    PestoFindActionPrevious = 2,
};

typedef NS_ENUM(NSInteger, PestoDownloadState) {
    PestoDownloadStateInProgress = 0,
    PestoDownloadStateComplete = 1,
    PestoDownloadStateCancelled = 2,
    PestoDownloadStateInterrupted = 3,
    /// Chrome dropped it from its own list (an extension's chrome.downloads.erase, chrome://downloads' Remove), after
    /// its last update: Pesto's rows go too (bug-1382).
    PestoDownloadStateRemoved = 4,
};

/// What a download's menu asks of it (bug-272).
typedef NS_ENUM(NSInteger, PestoDownloadControl) {
    PestoDownloadControlPause = 0,
    PestoDownloadControlResume = 1,
    PestoDownloadControlCancel = 2,
};

/// Where a page's context menu opens a link that isn't for a tab.
typedef NS_ENUM(NSInteger, PestoLinkWindow) {
    PestoLinkWindowNew = 0,
    PestoLinkWindowIncognito = 1,
    PestoLinkWindowLittle = 2,
};

/// Chromium's own strings that Pesto's page menus use (bug-276).
typedef NS_ENUM(NSInteger, PestoChromiumString) {
    /// "Open Link in New &Tab"
    PestoChromiumStringOpenLinkInNewTab = 0,
    /// Google Lens's "Search Image with $1"
    PestoChromiumStringSearchLensForImage = 1,
    /// Chrome's own "&Search $1 for Image"
    PestoChromiumStringSearchWebForImage = 2,
};

/// The page's media session as Chromium reports it (MediaSessionInfo's state, bug-411).
typedef NS_ENUM(NSInteger, PestoMediaSessionState) {
    /// No media holds audio focus: nothing plays, or what played ended or left the page.
    PestoMediaSessionStateInactive = 0,
    PestoMediaSessionStateActive = 1,
    /// Playing, quieter while another app's sound has the focus for a moment.
    PestoMediaSessionStateDucking = 2,
    /// Paused, still holding the focus.
    PestoMediaSessionStateSuspended = 3,
};

PESTO_EXPORT @interface PestoDownloadInfo : NSObject
@property (nonatomic) uint32_t identifier;
@property (nonatomic, copy) NSString *url;
@property (nonatomic, copy) NSString *fullPath;
@property (nonatomic, copy) NSString *suggestedName;
@property (nonatomic) int64_t receivedBytes;
@property (nonatomic) int64_t totalBytes;
@property (nonatomic) NSInteger percent;
@property (nonatomic) PestoDownloadState state;
/// In progress but paused (Chromium's IsPaused); `state` stays in progress.
@property (nonatomic) BOOL paused;
@end

/// The connection of the page on screen (Chromium's SSL status of the visible navigation entry).
PESTO_EXPORT @interface PestoSSLStatus : NSObject
/// The page came over a connection with a certificate (https, whatever the certificate's errors).
@property (nonatomic) BOOL secureConnection;
/// net::CertStatus bits: the certificate's errors and notes.
@property (nonatomic) NSUInteger certStatus;
/// net::SSLStatus::ContentStatus bits: http content the page showed or ran.
@property (nonatomic) NSUInteger contentStatus;
/// The server's certificate, then its issuers, DER encoded; empty without a certificate.
@property (nonatomic, copy) NSArray<NSData *> *certificates;
@end

@protocol PestoBrowserDelegate <NSObject>
- (void)browser:(PestoBrowser *)browser didChangeTitle:(NSString *)title;
- (void)browser:(PestoBrowser *)browser didChangeURL:(NSString *)url;
- (void)browser:(PestoBrowser *)browser didChangeLoading:(BOOL)loading canGoBack:(BOOL)canGoBack canGoForward:(BOOL)canGoForward;
- (void)browser:(PestoBrowser *)browser didChangeProgress:(double)progress;
- (void)browser:(PestoBrowser *)browser didFinishLoadingURL:(NSString *)url title:(NSString *)title statusCode:(NSInteger)statusCode;
- (void)browser:(PestoBrowser *)browser didLoadFavicon:(NSImage *)image forURL:(NSString *)iconURL;
- (void)browser:(PestoBrowser *)browser didChangeStatusMessage:(NSString *)message;
/// The page's toolbar colour as "#RRGGBB", or "" when unknown. Pesto reads it off the page's pixels
/// (ToolbarSampler, bug-629); the engines don't report theme-color, which Arc ignores. An Easel reports its own.
- (void)browser:(PestoBrowser *)browser didReportThemeColor:(NSString *)hex;
- (void)browser:(PestoBrowser *)browser didChangeFullscreen:(BOOL)fullscreen;
/// Cmd-click, middle-click and similar: open a plain new tab.
- (void)browser:(PestoBrowser *)browser requestsNewTabWithURL:(NSString *)url inBackground:(BOOL)background;
/// window.open / target=_blank: return a popup host (a PestoBrowser created with
/// a nil URL) so the popup keeps its opener relationship, or nil to block it.
- (nullable PestoBrowser *)browser:(PestoBrowser *)browser popupHostForURL:(NSString *)url inBackground:(BOOL)background;
/// The area DevTools dock in (Pesto docks them inside the content card), asked before Chrome makes them.
- (nullable NSView *)devToolsHostViewForBrowser:(PestoBrowser *)browser;
/// DevTools were made: `view.window` is the borderless window that holds their frontend, to be docked in the
/// page's card.
- (void)browser:(PestoBrowser *)browser didCreateDevToolsView:(NSView *)view;
/// The DevTools browser closed (either mode).
- (void)browserDidCloseDevTools:(PestoBrowser *)browser;
/// Chrome-style hosting: the page's window exists (also for popups).
- (void)browser:(PestoBrowser *)browser didCreateHostWindow:(NSWindow *)window;
/// Chrome's docked DevTools frontend placed the page: `bounds` are points with a
/// top-left origin inside the DevTools window's content view (setInspectedPageBounds).
- (void)browser:(PestoBrowser *)browser devToolsPageBounds:(NSRect)bounds;
/// Chrome's DevTools frontend docked (YES) or undocked into its own window (NO).
- (void)browser:(PestoBrowser *)browser devToolsDocked:(BOOL)docked;
/// Reserved shortcuts, before the page sees the key. Return YES to consume.
- (BOOL)browser:(PestoBrowser *)browser handleKeyEvent:(NSEvent *)event;
/// Keys the page did not handle (Chrome gives the page first chance at
/// unreserved shortcuts like ⌘F). Return YES to consume.
- (BOOL)browser:(PestoBrowser *)browser handleUnhandledKeyEvent:(NSEvent *)event;
- (void)browser:(PestoBrowser *)browser didUpdateDownload:(PestoDownloadInfo *)download;
/// Ask the user. `kinds` is a bitmask: 1 = camera, 2 = microphone,
/// 4 = location, 8 = notifications, 16 = a type PestoEngine has no bit for, and from
/// 1 << 5 Chrome's other types (KindOf in engine/chromium/pesto/permission_prompt.mm, worded by PestoCore's
/// PermissionPrompt).
- (void)browser:(PestoBrowser *)browser requestsPermissionForOrigin:(NSString *)origin kinds:(NSUInteger)kinds completion:(void (^)(BOOL allowed))completion;
- (void)browserDidReceiveFocus:(PestoBrowser *)browser;
- (void)browserDidClose:(PestoBrowser *)browser;
@optional
/// Whether the page being made starts hidden, so its video waits until it is shown: a tab opened behind the
/// page in front (bug-552). Asked as the page is made and as a tab takes a spare; without it, pages start shown.
- (BOOL)browserStartsHidden:(PestoBrowser *)browser;

/// Chrome's notice for this page's full screen or locks, or None when it ends; `force`: show it again even when
/// it hasn't changed (the page asked again). Pesto shows it as Arc's toast.
- (void)browser:(PestoBrowser *)browser exclusiveAccessNotice:(PestoExclusiveAccessNotice)notice force:(BOOL)force;
/// The page's context menu: Open Link in New Window, Little Window or Incognito Window.
- (void)browser:(PestoBrowser *)browser requestsWindowWithURL:(NSString *)url kind:(PestoLinkWindow)kind;
/// The page's context menu: Open Link in Split View, a pane beside this page (bug-257). Without it
/// the menu has no such item (a Little Window's page).
- (void)browser:(PestoBrowser *)browser requestsSplitPaneWithURL:(NSString *)url;
/// Chromium wants to download `url` for this page. `clickModifiers` (AppKit's flags) and
/// `clickAge` (seconds since) are the page's last click, or Return in it; `clickAge` is negative
/// when there was none. Return YES when that was an Option-click on a link, which Chromium makes
/// a download and Arc opens in Split View (bug-298): the download doesn't start, and the delegate
/// opens the pane once Chromium's call has returned.
- (BOOL)browser:(PestoBrowser *)browser opensSplitForDownloadURL:(NSString *)url
  clickModifiers:(NSUInteger)clickModifiers clickAge:(NSTimeInterval)clickAge;
/// The page's context menu on an image: Capture Image… at `point` (page points from the top
/// left). Without it the menu has no such item.
- (void)browser:(PestoBrowser *)browser requestsCaptureOfImageAt:(NSPoint)point;
/// A video of this page entered or left Chromium's Picture in Picture window
/// (whether the page, the user or Pesto asked for it).
- (void)browser:(PestoBrowser *)browser didChangePictureInPicture:(BOOL)active;
/// The video in the Picture in Picture window started or stopped playing.
- (void)browser:(PestoBrowser *)browser didChangePictureInPicturePlayback:(BOOL)playing;
/// Where the video in the Picture in Picture window is, in seconds, and how long it is
/// (0 for a stream with no end). Sent as the video plays and after a seek.
- (void)browser:(PestoBrowser *)browser didChangePictureInPictureTime:(double)position duration:(double)duration;
/// The colour the page paints behind its content (root/body background, else the
/// canvas colour of its color scheme), as "#RRGGBB"; "" when a new page starts loading
/// and has not reported one yet (show +[PestoBrowser pageCanvasColor] then). The shell fills
/// the area under the page window with it, so a page lagging behind a resize shows no white edge.
- (void)browser:(PestoBrowser *)browser didReportBackgroundColor:(NSString *)hex;
/// Find in page progress: `count` matches, `activeMatch` is the highlighted one
/// (1-based). Either is -1 while Chromium has no new value for it.
/// The immutable generation/purpose belongs to the caller's query session; identifier/final
/// are native engine evidence (WebKit has no native identifier and reports -1).
- (void)browser:(PestoBrowser *)browser didFindMatches:(NSInteger)count activeMatch:(NSInteger)activeMatch
    generation:(NSUUID *)generation quote:(BOOL)quote identifier:(NSInteger)identifier finalUpdate:(BOOL)finalUpdate;
/// Chrome's native Find commands use the app's Find panel, keeping one search owner.
- (void)browser:(PestoBrowser *)browser requestsFindAction:(PestoFindAction)action;
/// The page started or stopped using the camera or microphone.
- (void)browser:(PestoBrowser *)browser didChangeMediaCapture:(BOOL)capturing;
/// A call's tab sharing changed for the page (`isBeingShared`, `canShareInstead`): it started or stopped being
/// the tab a page shares (getDisplayMedia), or the call can now switch to it.
- (void)browserDidChangeTabSharing:(PestoBrowser *)browser;
/// Chromium dropped the page's permission request before Pesto answered it (the page navigated or
/// closed, or a newer request replaced it): its sheet should go, and its completion does nothing.
- (void)browserWithdrewPermissionRequest:(PestoBrowser *)browser;
/// Chromium's extension install prompt for this page, about to show (bug-998): the prompt as PestoCore's
/// ExtensionInstallAsk reads it (keys in ExtensionInstallAsk.Key), the extension's icon, and how long Chromium keeps
/// its Add button off. Return a block that takes Pesto's sheet down, and call `completion` once, YES for Add Extension;
/// return nil to leave the prompt to Chromium's dialog. Chromium calls the block when it takes the prompt away (the
/// extension or its profile went), and `completion` then does nothing. Only the Chromium engine asks.
- (void (^_Nullable)(void))browser:(PestoBrowser *)browser asksExtensionInstall:(NSDictionary<NSString *, id> *)prompt
    icon:(nullable NSImage *)icon acceptDelay:(NSTimeInterval)acceptDelay completion:(void (^)(BOOL accepted))completion;
/// Chromium's "Save password?" for this page, about to show (bug-1513): the prompt as PestoCore's PasswordSavePrompt reads it
/// (keys in PasswordSavePrompt.Key). Return a block that takes Pesto's sheet down, and call `completion` once with a
/// PasswordSavePrompt.Answer raw value; return nil to leave the prompt to Chromium's bubble. Chromium calls the block
/// when it takes the prompt away (the page navigated or closed, or another prompt came), and `completion` then does
/// nothing. Only the Chromium engine asks.
- (void (^_Nullable)(void))browser:(PestoBrowser *)browser asksPasswordSave:(NSDictionary<NSString *, id> *)prompt
    completion:(void (^)(NSInteger answer))completion;
/// A page made with a saved history (-initWithFrame:…history:): `count` entries went in, or
/// `error` says why none did and the page loaded its address instead.
- (void)browser:(PestoBrowser *)browser didRestoreHistoryEntries:(NSInteger)count error:(nullable NSString *)error;
/// The page started or stopped playing sound (see `isAudible`).
- (void)browser:(PestoBrowser *)browser didChangeAudible:(BOOL)audible;
/// The page's media session changed (bug-411): its state, and whether Chrome's global media controls
/// offer it (`controllable`: media over 5 s or of unknown length, or a page media session with a
/// playbackState; never a ding alone or Web Audio). Only an engine whose `reportsMediaSession` is YES
/// sends it; the sidebar player follows it then instead of the audible state.
- (void)browser:(PestoBrowser *)browser didChangeMediaSessionState:(PestoMediaSessionState)state controllable:(BOOL)controllable
    NS_SWIFT_NAME(browser(_:didChangeMediaSessionState:controllable:));
/// The page's call changed (bug-1054): the microphone or camera state its media session gave
/// (setMicrophoneActive, setCameraActive), or which call actions it handles (togglemicrophone,
/// togglecamera, hangup). `Pesto.mediaSession` says what they are now. Chrome's framework sends it.
- (void)browserDidChangeMediaSessionCall:(PestoBrowser *)browser;
/// The page's sound started or stopped as it happened, before the 2 s that `isAudible` and
/// `browser:didChangeAudible:` hold a quiet page audible.
- (void)browser:(PestoBrowser *)browser didChangeSoundPlaying:(BOOL)playing;
/// Chrome's bars over the page changed (`infoBars`): "<extension> started debugging this browser" and the other
/// yes/no bars Chrome shows in a tab.
- (void)browser:(PestoBrowser *)browser didChangeInfoBars:(NSArray<NSDictionary<NSString *, id> *> *)infoBars;
/// `hasCommittedLoad` changed: the main frame committed, or a new navigation started.
- (void)browser:(PestoBrowser *)browser didChangeCommittedLoad:(BOOL)committed;
/// The main frame moved to `url` without a new document (pushState, replaceState, a link to #part). `replaced`: the
/// page changed its own entry's address (replaceState); otherwise it is a page of its own in the tab's history.
/// Only the Chromium engine reports it.
- (void)browser:(PestoBrowser *)browser didNavigateWithinPageToURL:(NSString *)url replaced:(BOOL)replaced;
/// The page's main-frame load failed with a net error (ERR_ABORTED, a navigation cut off,
/// is left out): `url` is the address that failed.
- (void)browser:(PestoBrowser *)browser didFailLoadingURL:(NSString *)url errorCode:(NSInteger)errorCode;
/// An extension asked to bring this page's tab to the front (chrome.tabs.update with
/// active: true; engine/chromium/patches/extension-tab-activate.patch; on the engine also
/// chrome.windows.update with focused: true for its window's active tab,
/// engine/chromium/patches/extension-window-focus.patch, bug-503), or with byPage the page
/// did (window.focus(), or clients.focus() from a notification click; page-activate.patch).
- (void)browserRequestsActivation:(PestoBrowser *)browser byPage:(BOOL)byPage;
/// The pop-ups Chromium's pop-up blocker holds back on the page changed: one was blocked, or the
/// list was cleared by a navigation (engine/chromium/patches/blocked-popups.patch). `ids` and `urls`
/// pair up, oldest first; both are empty when nothing is blocked (PestoCore's BlockedPopups).
- (void)browser:(PestoBrowser *)browser didChangeBlockedPopups:(NSArray<NSNumber *> *)ids urls:(NSArray<NSString *> *)urls;
/// Arc's Peek: a link the user clicked (`shiftClick` NO: before it navigates the page or
/// opens as a target=_blank tab) or Shift-clicked (YES, instead of a new window). Return
/// YES to show it in a Peek; the page then stays where it is.
- (BOOL)browser:(PestoBrowser *)browser opensPeekForURL:(NSString *)url shiftClick:(BOOL)shiftClick newTab:(BOOL)newTab;
/// A page that window.open made without noopener, and that its opener holds on to, asks for a new tab in front (the
/// engine only; WebKit keeps every window.open a pop-up). YES keeps it a pop-up of its own (popupHostForURL) instead of
/// asking opensPeekForURL, which would drop it for a Peek or a load in place (Dropbox's Print in a Little Window, bug-1335).
- (BOOL)browser:(PestoBrowser *)browser keepsOpenedPageForURL:(NSString *)url;
/// Arc's "Open Little Arc when clicking on links with ⌥⌘ held": a link the user clicked asks for Chromium's
/// split view or a background tab. `clickModifiers` (AppKit's flags) and `clickAge` (seconds, -1 when none)
/// are the page's last click or Return, as for a download. Return YES to show it in a Little Window; the page
/// then stays where it is.
- (BOOL)browser:(PestoBrowser *)browser opensLittleWindowForURL:(NSString *)url
  clickModifiers:(NSUInteger)clickModifiers clickAge:(NSTimeInterval)clickAge;
/// A main-frame navigation (a link, a redirect, history, an address Pesto loaded) before its request
/// goes out; `method` is its HTTP method. Return YES to cancel it here because Pesto shows `url` in
/// another engine (ProtectedMediaSites: WebKit for DRM services). Called on the main thread from
/// inside Chromium: don't close the browser before returning.
- (BOOL)browser:(PestoBrowser *)browser handsOffNavigationToURL:(NSString *)url method:(NSString *)method;
/// The DevTools frontend shows `panel` ("elements", "console", "network", …): on load, and
/// on every switch, from Pesto or the frontend's own tab bar.
- (void)browser:(PestoBrowser *)browser devToolsShowsPanel:(NSString *)panel;
/// The DevTools frontend asks for the keys: its bringToFront, and the element picker letting go after a pick on
/// the page (whose click left the keys with the page).
- (void)browserDevToolsWantsKeys:(PestoBrowser *)browser;
@end

PESTO_EXPORT @interface PestoBrowser : NSObject
@property (nonatomic, weak, nullable) id<PestoBrowserDelegate> delegate;
/// Embedded hosting: a plain NSView that owns the Chromium view. Put
/// it in your hierarchy and size it; Chromium follows.
@property (nonatomic, readonly) NSView *containerView;
/// Chrome-style hosting (see +[PestoEngineRuntime setChromeHosting:]): the page
/// lives in its own frameless Chrome window, delivered through
/// -browser:didCreateHostWindow:. Attach it as a child window and size it.
@property (nonatomic, readonly, nullable) NSWindow *hostWindow;
@property (nonatomic, readonly, copy) NSString *currentURL;
@property (nonatomic, readonly, copy) NSString *currentTitle;
@property (nonatomic, readonly) BOOL isLoading;
/// NO from the start of a main-frame navigation until it commits (the server answered and the
/// new page began to load), YES after.
@property (nonatomic, readonly) BOOL hasCommittedLoad;
/// The address the main frame is navigating to, redirects followed (OnBeforeBrowse); what a
/// page still waiting for its answer is waiting for (bug-256). nil before the first.
@property (nonatomic, readonly, copy, nullable) NSString *navigatingURL;
/// Main-frame navigations started (not redirects): another one restarts a wait.
@property (nonatomic, readonly) NSInteger navigationStarts;
@property (nonatomic, readonly) BOOL canGoBack;
@property (nonatomic, readonly) BOOL canGoForward;
@property (nonatomic, readonly) BOOL isCreated;
@property (nonatomic, readonly) BOOL isClosed;
/// YES once the page closed itself (window.close()) rather than through -close.
@property (nonatomic, readonly) BOOL closedByPage;
@property (nonatomic, readonly) BOOL hasDevTools;
/// Chromium's window for this page's DevTools frontend while they are open, wherever Pesto put it
/// (docked over the page area, or a window of its own); nil when closed.
@property (nonatomic, readonly, nullable) NSWindow *devToolsWindow;
/// Anything you want to hang on the browser (Swift stores the tab id).
@property (nonatomic, strong, nullable) id userInfo;
/// Runs in the shared off-the-record profile (+[PestoEngineRuntime endIncognitoSession]).
@property (nonatomic, readonly) BOOL isIncognito;
/// Offscreen page backing live Easel captures.
@property (nonatomic, readonly) BOOL isEaselCapture;
- (instancetype)initEaselCaptureWithURL:(NSString *)url profilePath:(nullable NSString *)profilePath NS_SWIFT_NAME(init(easelURL:profilePath:));
/// DevTools protocol events of this browser's own session (method, params JSON), on the main
@property (nonatomic, copy, nullable) void (^devToolsEventHandler)(NSString *method, NSString *params);
/// The profile folder this page's cookies, logins and storage live in (a space's own
/// profile, under the cache root), or nil for the Default profile.
@property (nonatomic, readonly, copy, nullable) NSString *profilePath;

/// Pass a URL to create a browser now. Pass nil to create a popup host that
/// adopts the next popup Chromium gives it (see -browser:popupHostForURL:...).
- (instancetype)initWithFrame:(NSRect)frame url:(nullable NSString *)url delegate:(nullable id<PestoBrowserDelegate>)delegate;
- (instancetype)initWithFrame:(NSRect)frame url:(nullable NSString *)url delegate:(nullable id<PestoBrowserDelegate>)delegate
                    incognito:(BOOL)incognito;
- (instancetype)initWithFrame:(NSRect)frame url:(nullable NSString *)url delegate:(nullable id<PestoBrowserDelegate>)delegate
                    incognito:(BOOL)incognito profilePath:(nullable NSString *)profilePath;
/// An extension's side panel page (`url`). Chromium counts every page Pesto hosts as a tab; this
/// one is marked as a side panel (Pesto.extensionSidePanel, engine/chromium/pesto/page_protocol.mm) before it loads,
/// so that, as in Chrome, it has no tab: no `sender.tab` on its messages, `tabs.getCurrent()`
/// gives undefined, and `runtime.getContexts()` lists it as SIDE_PANEL (bug-265).
- (instancetype)initWithFrame:(NSRect)frame extensionSidePanelURL:(NSString *)url
                     delegate:(nullable id<PestoBrowserDelegate>)delegate profilePath:(nullable NSString *)profilePath;
/// Duplicate a live page in the same Chromium profile, including its session storage (bug-1893).
- (instancetype)initWithFrame:(NSRect)frame url:(NSString *)url delegate:(nullable id<PestoBrowserDelegate>)delegate
                    incognito:(BOOL)incognito profilePath:(nullable NSString *)profilePath
                  duplicating:(PestoBrowser *)source;
/// A page that opens with a saved back and forward list (bug-273): `history` is what
/// Pesto.getHistory returned ({"history": base64, "index": n}). The page is made without an
/// address, the list goes in before anything loads, and the current entry loads; if the list
/// can't go in (an older engine, a damaged file) `url` loads instead.
- (instancetype)initWithFrame:(NSRect)frame url:(NSString *)url delegate:(nullable id<PestoBrowserDelegate>)delegate
                    incognito:(BOOL)incognito profilePath:(nullable NSString *)profilePath
                      history:(nullable NSDictionary<NSString *, id> *)history;
/// A page made ahead for the next tab that needs one (SparePages): Chromium makes the page and its
/// window now, when nothing waits on it, with no address and no delegate; the window stays hidden and
/// extensions don't see it as a tab (Pesto.setSpare, spare-pages.patch). -takeSpareWithURL:history:
/// gives it its address, after the caller has set the delegate.
- (instancetype)initSpareWithFrame:(NSRect)frame profilePath:(nullable NSString *)profilePath;
@property (nonatomic, readonly) BOOL isSpare;
/// A spare page becomes a tab's page: it loads `url`, or the saved back and forward list `history`
/// (as -initWithFrame:…history: takes it) with `url` as its current entry.
- (void)takeSpareWithURL:(NSString *)url history:(nullable NSDictionary<NSString *, id> *)history;

- (void)loadURL:(NSString *)url;
- (void)goBack;
- (void)goForward;
- (void)reload;
/// Chrome's pop-up setting for the page's site: YES once pop-ups are always allowed there.
@property (nonatomic, readonly) BOOL popupsAllowed;
/// Always allows pop-ups on the page's site (Chrome's site setting), or goes back to blocking.
- (void)setPopupsAllowed:(BOOL)allowed;
- (void)reloadIgnoringCache;
- (void)stopLoading;
/// Leaves element fullscreen (a video), as Esc does.
- (void)exitFullscreen;
/// The page holds the keyboard with Esc in it (navigator.keyboard.lock() in full screen: a cloud desktop, a game).
/// A press of Esc is then the page's, and only holding it leaves full screen, which Chrome does itself (its
/// KeyboardLockController). NO in WebKit.
@property (nonatomic, readonly) BOOL holdsEscapeKey;
- (void)setFocused:(BOOL)focused;
/// Chrome's bars over the page, top first: `id` (NSNumber), `message`, `ok` and `cancel` (button titles, when the
/// bar has them), `link` (its link's title, when it has one) and `closeable` (an NSNumber: it has a ✕).
@property (nonatomic, readonly) NSArray<NSDictionary<NSString *, id> *> *infoBars;
/// A press on a bar of `infoBars`: "ok", "cancel", "link" or "close".
- (void)infoBar:(NSInteger)identifier action:(NSString *)action;
- (void)showDevToolsInspectingPoint:(NSPoint)point;
- (void)showDevTools;
/// What the next -showDevTools asks of the frontend, as Chrome's DevToolsToggleAction does: a
/// panel to select ("console", "network", "elements"), or "inspect" for the element picker. Done
/// once the frontend is up (at once when DevTools are already open), then cleared.
@property (nonatomic, copy, nullable) NSString *devToolsAction;
/// Does devToolsAction in DevTools already open, without showing them again; a frontend
/// still loading does it once up.
- (void)applyDevToolsAction;
- (void)closeDevTools;
- (double)zoomLevel;
- (void)setZoomLevel:(double)level;
/// Chrome's own zoom bubble is up over the page (it never should be: Pesto shows its zoom toast, bug-964).
- (BOOL)chromeZoomBubbleShowing;
/// A fresh generation restarts native Find; next/previous keep the same generation.
- (void)findText:(NSString *)text forward:(BOOL)forward matchCase:(BOOL)matchCase findNext:(BOOL)findNext
    generation:(NSUUID *)generation quote:(BOOL)quote;
- (void)stopFinding:(BOOL)clearSelection;
/// A Boost's colours (bug-602): the page draws every colour but its images through Arc's colorize, 6 comma-separated
/// numbers (Boost.tint); nil or empty for none. Also for a page Chromium hasn't made yet.
- (void)setBoostTint:(nullable NSString *)tint;
/// Mutes the page, also one Chromium hasn't made yet: it starts muted (bug-387).
- (void)setAudioMuted:(BOOL)muted;
/// Whether Chromium has the page muted (WebContents::IsAudioMuted), NO before it made it.
- (BOOL)isAudioMuted;
/// Pops the page's video out into Chromium's floating Picture in Picture
/// window. Manual requests toggle (a second call brings the video back).
/// `automatic` is the "leaving a video tab" case: only a playing video of some
/// size qualifies, and nothing happens when there is none.
- (void)requestPictureInPictureAutomatic:(BOOL)automatic NS_SWIFT_NAME(requestPictureInPicture(automatic:));
- (void)exitPictureInPicture;
/// Picture in Picture's close button: the video pauses and goes back to the page, as in Arc
/// and Chrome (back to tab and returning to the tab keep it playing).
- (void)closePictureInPicture;
/// YES while a video of this page is in the Picture in Picture window.
@property (nonatomic, readonly) BOOL isInPictureInPicture;
/// YES while that video is playing.
@property (nonatomic, readonly) BOOL isPictureInPicturePlaying;
/// The page is using the camera or microphone, as Chrome's tab recording indicator counts it.
@property (nonatomic, readonly) BOOL isCapturingMedia;
/// The page is the tab a call shares (Chrome's tab capture: getDisplayMedia, or casting the tab). Arc rings
/// it in yellow, in the sidebar and around the page.
@property (nonatomic, readonly) BOOL isBeingShared;
/// A call shares another tab and can switch to this one (Chrome's "Share this tab instead").
@property (nonatomic, readonly) BOOL canShareInstead;
/// Makes the call share this page instead of the tab it shares. NO when it can't (`canShareInstead`).
- (BOOL)shareInstead;
/// The page is playing sound, in any frame (Chromium's audible state). Like Chrome's tab
/// speaker it stays YES for 2 s after the page goes quiet. Muting the tab doesn't change it.
@property (nonatomic, readonly) BOOL isAudible;
/// The sound that last started or stopped is one Chrome's global media controls leave out
/// (Chromium's media session isn't controllable): a sound under 5 s, such as a notification
/// ding, or Web Audio alone. The sidebar player makes no card for it, as Arc (bug-411).
@property (nonatomic, readonly) BOOL hasUncontrollableSound;
/// The engine sends `browser:didChangeMediaSessionState:controllable:` (Chrome's framework does,
/// WebKit pages don't).
@property (nonatomic, readonly) BOOL reportsMediaSession;
/// Play/pause the video in the Picture in Picture window.
- (void)togglePictureInPicturePlayback;
/// Seek the video in the Picture in Picture window by `seconds` (negative = back).
- (void)skipPictureInPictureBy:(double)seconds NS_SWIFT_NAME(skipPictureInPicture(by:));
/// Seek the video in the Picture in Picture window to `seconds` from its start.
- (void)seekPictureInPictureTo:(double)seconds NS_SWIFT_NAME(seekPictureInPicture(to:));
- (void)print;
/// One of Chrome's own commands by its IDC name ("IDC_ROUTE_MEDIA" for Cast…, "IDC_TASK_MANAGER"),
/// where Chromium can run it for this page. NO when it can't.
- (BOOL)runChromeCommand:(NSString *)name NS_SWIFT_NAME(runChromeCommand(_:));
/// An extension's own command from its keyboard shortcut (chrome://extensions/shortcuts) outside Global scope:
/// commands.onCommand with this page as the active tab, after granting activeTab if the extension asks for it, as
/// Chrome's ExtensionKeybindingRegistry delivers it (bug-701). Chrome catches the key on its own browser window, which
/// Pesto never shows. NO when the extension isn't enabled in this page's profile.
- (BOOL)runExtensionCommand:(NSString *)command extension:(NSString *)extensionID NS_SWIFT_NAME(runExtensionCommand(_:extension:));
/// An extension's own rows in its toolbar button's menu (chrome.contextMenus with an "action" context), as
/// Chrome's extension menu lists them above its own rows (bug-695): dictionaries with "id", "title", "enabled" and
/// "checked" (NSNumber), "kind" ("normal", "checkbox", "radio", "separator") and "children" (the same, for a
/// submenu). Empty when the extension isn't enabled in this page's profile or has none.
- (NSArray<NSDictionary<NSString *, id> *> *)extensionActionMenuItems:(NSString *)extensionID NS_SWIFT_NAME(extensionActionMenuItems(_:));
/// Runs one of those rows ("id") as Chrome's menu does: contextMenus.onClicked with this page as the tab.
- (BOOL)runExtensionMenuItem:(NSString *)itemID extension:(NSString *)extensionID NS_SWIFT_NAME(runExtensionMenuItem(_:extension:));
/// The extension's site access on this page, as Chrome's extension menu shows it (bug-695, legacy InitMenu): nil when
/// it asks for none (no host permissions, no activeTab) or isn't enabled in this page's profile; @{"cantAccess": @YES}
/// when it may never run here (PermissionsManager can't select "on click": chrome://, the Web Store); otherwise
/// "site" (the host as the menu names it), "current" ("onClick", "onSite", "onAllSites") and "enabled" (the ones
/// CanUserSelectSiteAccess allows). Engine only.
- (nullable NSDictionary<NSString *, id> *)extensionSiteAccess:(NSString *)extensionID NS_SWIFT_NAME(extensionSiteAccess(_:));
/// Sets it for this page's site ("onClick", "onSite", "onAllSites"), as Chrome's menu does (SitePermissionsHelper::
/// UpdateSiteAccess). NO when Chromium wouldn't offer that choice here.
- (BOOL)setExtensionSiteAccess:(NSString *)access extension:(NSString *)extensionID NS_SWIFT_NAME(setExtensionSiteAccess(_:extension:));
/// Removes the extension from this page's profile, as chrome://extensions' Remove does (no dialog: the app asks).
/// NO when Chromium can't (a policy-installed extension) or it isn't installed there.
- (BOOL)uninstallExtension:(NSString *)extensionID NS_SWIFT_NAME(uninstallExtension(_:));
/// "Always allow `origin` to open links of this type in the associated app" for `scheme`, kept in this page's profile as
/// Chrome's external protocol dialog keeps it: that origin then opens the app without asking (bug-785). Only an
/// origin Chrome may remember (appLinkOriginIsRememberable).
- (void)allowAppLinkScheme:(NSString *)scheme fromOrigin:(NSString *)origin NS_SWIFT_NAME(allowAppLink(scheme:fromOrigin:));
/// Install Page as App… (bug-470): reads what installing this page as an app of its own would make, on the
/// main queue: name (the manifest's, else the page's title), startURL, scope, hasManifest (NO for a site installed from
/// its title and icon, as Safari's Add to Dock does) and icon (PNG data), or nil when it can't be installed. The
/// install waits for -finishAppInstallNamed:.
- (void)prepareAppInstall:(void (^)(NSDictionary<NSString *, id> *_Nullable info))completion
    NS_SWIFT_NAME(prepareAppInstall(_:));
/// Installs it under `name` (nil cancels) in a window of its own and writes its launcher to ~/Applications/Web Apps
/// (+launchApp:profilePath: opens it). `completion` gets the app's id, or nil.
- (void)finishAppInstallNamed:(nullable NSString *)name completion:(void (^)(NSString *_Nullable appID))completion
    NS_SWIFT_NAME(finishAppInstall(named:completion:));
- (void)executeJavaScript:(NSString *)script;
/// Asks the page for its background colour again (-browser:didReportBackgroundColor:);
/// pages can switch themes without a load.
- (void)probeBackgroundColor;
/// What the page area shows before a page reports its background: Arc's black while
/// websites are dark, white while they are light.
@property (class, nonatomic, readonly) NSColor *pageCanvasColor;
/// The colour the page area shows between this page and the next one in the tab, from when the next takes the
/// screen until it first draws ("#RRGGBB", PestoCore's PageHandover); nil: +pageCanvasColor (bug-2070).
/// Engines before 159.0.8154.113-3 don't have it.
@property (nonatomic, copy, nullable) NSString *handoverColor;
/// Runs script in this browser's DevTools frontend, if open (debug aid behind pesto://debug?devtoolsjs=).
- (void)executeJavaScript:(NSString *)script inDevTools:(BOOL)inDevTools;
/// Runtime.evaluate (`params` without a context) in the main frame's isolated world `world`,
/// where the isolated document start script runs.
- (void)evaluateInIsolatedWorld:(NSString *)world params:(NSString *)params
                     completion:(void (^)(NSString * _Nullable result, NSString * _Nullable error))completion;
/// Ask's effect authorization is checked again after isolated-world setup, immediately before IPC.
/// A dispatched renderer command cannot be atomically revoked; callers also fence the document in JS.
- (void)evaluateInIsolatedWorld:(NSString *)world params:(NSString *)params
                      ifCurrent:(BOOL (^)(void))ifCurrent
                     completion:(void (^)(NSString * _Nullable result, NSString * _Nullable error))completion;
/// Chrome DevTools Protocol call on this browser's own session (no DevTools window).
/// `params` is a JSON object string; the completion gets the result JSON or an error.
- (void)sendDevToolsMethod:(NSString *)method params:(NSString *)params
                completion:(void (^)(NSString * _Nullable result, NSString * _Nullable error))completion;
/// Scenarios: the page's DevTools host loses the page, as when Chrome shows a prerendered page in the tab, and a client
/// new to it enables the Page domain there; the completion gets the answer.
- (void)disconnectDevToolsHost:(void (^)(NSString *answer))completion;
/// The page on screen's connection; nil before anything has committed.
- (nullable PestoSSLStatus *)sslStatus;
- (void)notifyMoveOrResizeStarted;
/// Asynchronous. -browserDidClose: fires when Chromium is done.
- (void)close;
@end

PESTO_EXPORT @interface PestoEngineRuntime : NSObject
/// Call once, after NSApplication exists, before creating browsers.
/// Experiment: a Chrome-style (extension-capable) Views window; the handler gets its NSWindow.
+ (void)spikeChromeWindowWithURL:(NSString *)url handler:(void (^)(NSWindow *))handler;
/// Host pages as Chrome-style windows (Chrome extensions, Chrome's docked
/// DevTools) instead of embedded views. Set before any browser exists.
+ (void)setChromeHosting:(BOOL)enabled;
+ (BOOL)chromeHosting;
/// Whether pages can be made ahead for the next tab (SparePages).
+ (BOOL)supportsSparePages;
/// The "Open Link in New Tab" item at the top of a page's context menu: its title and whether it
/// opens its tab in the background. Read when a menu opens.
+ (void)setLinkMenuTitle:(NSString *)title opensInBackground:(BOOL)background;
/// One of Chromium's strings in the language Chromium runs in, as its resource bundle has it
/// (`$1` where a name goes, `&` before a mnemonic); nil before Chromium is up. Chromium 159 has no
/// "Search $1 for Image": SearchWebForImage is that English template when Chromium runs in English, else nil.
+ (nullable NSString *)chromiumString:(PestoChromiumString)string;
/// Gets the Google Lens item's title when an image's menu opens (main thread) and gives the title
/// of the image search item that replaces it, or nil to keep Chromium's item.
+ (void)setImageSearchTitle:(NSString *_Nullable (^)(NSString *lensTitle))block;
/// Run in every frame of every page browser before the page's own scripts (and once in the
/// document already loaded): `script` in the page's world, `isolatedScript` in the isolated
/// world named `world` (invisible to the page). Set before browsers are created; set again (the filter
/// lists' scriptlets changed, bug-845), pages already open run the new scripts from their next document on.
+ (void)setDocumentStartScript:(NSString *)script isolatedScript:(NSString *)isolatedScript world:(NSString *)world;
/// Third-party ad and tracker blocking: subresource and subframe requests whose host
/// (or a parent domain) is on the blocked list are cancelled when they are third-party
/// to the tab's top-level page. Main-frame navigations always load. Takes effect for
/// the next request, any time, from any thread. Off until enabled.
/// Chromium waits for the selected network rules in a newly loaded profile before navigating.
+ (void)setBundledNetworkRulesExpected:(BOOL)expected;
/// Apply the most recent helper activation on the Chromium UI thread.
+ (void)synchronizeBundledNetworkFilter;
+ (void)setContentBlockingEnabled:(BOOL)enabled;
+ (BOOL)contentBlockingEnabled;
/// Chrome's HTTPS-Only Mode ("Always use secure connections") in every profile:
/// http:// navigations are upgraded, and a site without HTTPS shows Chrome's warning
/// page before it loads. Profiles that load later get it too. Off until enabled.
+ (void)setHttpsOnlyModeEnabled:(BOOL)enabled;
/// Settings ▸ Privacy ▸ Fingerprinting protection in every profile, live in open pages: Pesto's
/// Chromium noises canvas, WebGL and offline-audio readback and reports 8 cores, with a seed per
/// site, profile and launch. Profiles that load later get it too. Off until enabled.
+ (void)setFingerprintingProtectionEnabled:(BOOL)enabled;
/// Arc's View ▸ Appearance ("Websites, Easels, and Notes will use:"): 0 Automatic (the Mac's),
/// 1 Light, 2 Dark. Chrome's colour mode in every profile, which pages' prefers-color-scheme and
/// Chrome's own pages follow; profiles that load later get it too.
+ (void)setWebsiteAppearance:(NSInteger)mode;
@property (class, nonatomic, readonly) NSInteger websiteAppearance;
/// Chrome's own Mode (chrome://settings/appearance) is the same setting: a choice made there
/// calls `handler` on the main thread with its mode (0, 1 or 2, as above), and every profile
/// already shows it (bug-630). Pesto's own setWebsiteAppearance: doesn't call it.
+ (void)setWebsiteAppearanceChangeHandler:(nullable void (^)(NSInteger mode))handler;
/// Engine-level Adaptive Dark Mode (Safari 27.3 design): darkens eligible light websites at paint time
/// via Blink's DarkModeFilter per WebContents, with no DOM/CSS injection. `dark` is whether websites
/// are in dark appearance, `everywhere` is the global switch, `sites` maps exact lowercase hosts to
/// YES (force dark) / NO (keep light), and `lightSubdomainHosts` lists lowercase domains whose
/// subdomains are kept light. Updates open pages live without reloading.
+ (void)setAdaptiveDarkMode:(BOOL)dark
                 everywhere:(BOOL)everywhere
                      sites:(NSDictionary<NSString *, NSNumber *> *)sites
        lightSubdomainHosts:(NSArray<NSString *> *)lightSubdomainHosts;
/// Chromium's secure DNS setting (chrome://settings/security), app-wide in Local State:
/// `dns_over_https.mode` and `dns_over_https.templates` as Chromium holds them now. nil
/// before Chromium is ready and once quitting starts.
+ (nullable NSString *)secureDNSMode;
+ (nullable NSString *)secureDNSTemplates;
/// Writes both, as chrome://settings/security does; Chromium's network service picks the
/// change up at once. NO when Chromium isn't ready, a policy sets them, or a write fails.
+ (BOOL)setSecureDNSMode:(NSString *)mode templates:(NSString *)templates;
/// A policy (DnsOverHttpsMode, DnsOverHttpsTemplates) sets secure DNS, so Settings can't.
+ (BOOL)secureDNSIsManaged;
/// Called on the main queue once Chromium is ready (at once if it already is) and after the
/// secure DNS setting changes.
+ (void)setSecureDNSChangeHandler:(nullable void (^)(void))handler;
/// Replaces the blocked list (bare domains; a domain also covers its subdomains).
+ (void)setContentBlockingPausedHosts:(NSArray<NSString *> *)hosts;
+ (void)setBlockedDomains:(NSArray<NSString *> *)domains;
/// Reads and installs a list file off the main thread: one domain per line or
/// hosts-file lines ("0.0.0.0 example.com"), # comments. The completion gets the
/// domain count (0 when the file can't be read) on the main queue.
+ (void)loadBlockedDomainsFromFile:(NSString *)path completion:(nullable void (^)(NSInteger count))completion;
+ (NSInteger)blockedDomainCount;
/// The blocking decision for a request made by a page, for diagnostics and tests.
+ (BOOL)shouldBlockRequestURL:(NSString *)requestURL onPageURL:(NSString *)pageURL;
/// Unpacked extension folders to load with --load-extension, set before initializing, and
/// for each in the same order the profile folders that load it ("Default|Profile <id>", "*"
/// for every profile), comma-separated; nil when every one loads in every profile.
+ (void)setExtensionPaths:(NSArray<NSString *> *)paths profiles:(nullable NSString *)profiles;
/// `locale` is Chromium's application locale ("zh-CN"); nil leaves Chromium's en-US.
+ (BOOL)initializeWithCachePath:(NSString *)cachePath
                 userAgentProduct:(NSString *)product
                          logPath:(NSString *)logPath
                           locale:(nullable NSString *)locale
                   useChromeStyle:(BOOL)useChromeStyle
                  useMockKeychain:(BOOL)useMockKeychain;
/// Chromium features to turn on at start beside the engine's own (ChromiumStartFeatures), set before
/// -runMessageLoop.
+ (void)setEnabledFeatures:(NSArray<NSString *> *)features;
/// Runs the Chromium-integrated AppKit run loop. Returns after -quitMessageLoop.
+ (void)runMessageLoop;
/// Runs `block` once Chromium is up and before the app finishes launching: from inside -runMessageLoop (ChromeMain
/// starts it there).
+ (void)whenReady:(void (^)(void))block;
+ (void)quitMessageLoop;
+ (void)shutdown;
/// Closes every browser, then quits the message loop once they are gone.
+ (void)closeAllBrowsersAndQuit;
+ (NSInteger)liveBrowserCount;
/// The last incognito window closed: the next incognito page starts a fresh
/// off-the-record profile (no cookies or storage carried over).
+ (void)endIncognitoSession;
/// YES when another Pesto is running and was told about this launch (exit quietly): after -runMessageLoop returns.
+ (BOOL)anotherInstanceWasNotified;
/// Called in the running instance when another launch is handed over.
+ (void)setRelaunchHandler:(void (^)(NSArray<NSString *> *urls))handler;
/// An extension's chrome.tabs.create (engine/chromium/pesto/bridge.mm): the
/// handler gets the URL, the Chromium profile folder the extension runs in, whether the tab
/// opens behind, and the page Chromium offers it through (the extension's current window).
/// It returns the popup host (a PestoBrowser made with a nil url) of the tab it opened, whose
/// page is then the tab Chromium made and the extension holds (bug-292), or nil to leave
/// the page to Chrome's own window and so to the stray page handler.
+ (void)setExtensionTabHandler:(PestoBrowser * _Nullable (^)(NSString *url, NSString * _Nullable profile, BOOL background,
                                                          PestoBrowser * _Nullable opener))handler;
/// Pages Chromium opens on its own (an extension's chrome.tabs.create when the extension tab
/// handler declines, windows.create, welcome pages after an extension loads). The handler gets
/// the URL to open as a Pesto tab and the Chromium profile folder it came from
/// ("Default", "Profile <id>"; nil off the record); Chrome's own window for it is closed.
/// Popup-type windows (windows.create({type: "popup"})) stay Chrome's windows.
+ (void)setStrayPageHandler:(void (^)(NSString *url, NSString * _Nullable profile))handler;
/// Tab groups in the hidden Browsers that hold Pesto's pages, which only an extension makes (chrome.tabs.group,
/// chrome.tabGroups.update, chrome.tabs.ungroup): after a change to a group, once the change is done, the handler gets
/// on the main thread the group's id (the engine's, for as long as the group lives), its title, its colour
/// (tab_groups::TabGroupColorId: 0 grey, 1 blue, 2 red, 3 yellow, 4 green, 5 pink, 6 purple, 7 cyan, 8 orange) and
/// its pages of Pesto's in the tab strip's order; no pages once the group closed. Several changes to a group in one task
/// come as one call. Chrome's ephemeral groups (its focus mode) are left out until Chrome promotes one. Not in an
/// engine built before it: ask respondsToSelector: first.
+ (void)setExtensionTabGroupHandler:(nullable void (^)(NSString *groupID, NSString *title, NSInteger color,
                                                       NSArray<PestoBrowser *> *pages))handler;
/// Where a new page's (or DevTools') Chromium window is first shown, in screen coordinates, given
/// its size; an empty rect leaves it where Chromium made it, the top left corner of the primary
/// display (bug-354). Asked on the main thread, before the window shows.
+ (void)setPageWindowStartHandler:(NSRect (^)(NSSize size))handler;
/// A new tab or window a page asks for (target=_blank, window.open) at another app's address
/// (spotify:): the handler gets the page's browser, the address and whether a click asked, and
/// returns YES when it took it (Pesto's "Open <app>?"); then no tab opens (bug-207). On the
/// main thread, before Peek and the delegate's popupHostForURL.
+ (void)setAppLinkHandler:(BOOL (^)(PestoBrowser *browser, NSString *url, BOOL userGesture))handler;
/// While the app-link handler runs (bug-785): the origin that started the address it is asked about, serialized
/// ("https://zoom.us", "chrome-extension://<id>"; an extension's chrome.tabs.update is the extension's own), nil when
/// there is none. Chrome's dialog names it and remembers "Always allow" for it.
+ (nullable NSString *)appLinkInitiatingOrigin;
/// Whether Chrome may remember "Always allow" for that origin (a potentially trustworthy one).
+ (BOOL)appLinkOriginIsRememberable;
/// Whether that origin was already allowed to open this kind of link: it opens the app without asking.
+ (BOOL)appLinkAllowedWithoutAsking;
/// The page's right-click View Page Source and View Frame Source: the handler gets the page's browser
/// and the address whose source to show, and opens it as Pesto's View Source does (bug-348).
+ (void)setViewSourceHandler:(void (^)(PestoBrowser *browser, NSString *url))handler;
/// Test hook: the next page context menu runs Chromium's command `name` (an IDC name, such as
/// "IDC_VIEW_SOURCE") as if it had been picked, instead of showing. NO for an unknown name.
+ (BOOL)runNextPageMenuCommand:(NSString *)name;
/// Test hook: the toast Chrome shows over a page host window (its "Image copied", bug-2058): "none", or
/// "showing <n>" with its ToastId number.
+ (NSString *)chromeToastState;
/// Where a page's download is saved (bug-190): the handler gets the browser's profile folder
/// (nil for Default and off the record) and the file name Chromium suggests, and calls `completion`
/// on the main thread with the full path to save to, or nil to cancel the download (a save panel
/// the user closed). Without a handler downloads go to ~/Downloads.
+ (void)setDownloadDestinationHandler:(void (^)(NSString * _Nullable profilePath, NSString *suggestedName,
                                                void (^completion)(NSString * _Nullable path)))handler;
/// Pauses, resumes or cancels a download still in progress, from its row's menu (bug-272); NO
/// when Chromium has no download in progress by that id. Its next update reports the change.
+ (BOOL)controlDownload:(uint32_t)identifier action:(PestoDownloadControl)action;
/// Renderer trouble and failed loads, for Pesto's performance recorder (bug-91): `kind` is
/// terminated, unresponsive, responsive or loadError; `detail` how it ended or the net error
/// code; `site` the host (nil for incognito, Pesto's own pages or a closed tab). Never a URL.
/// On the main thread. Chrome's "Page Unresponsive" dialog still shows.
+ (void)setProcessEventHandler:(void (^)(NSString *kind, NSString *detail, NSString *_Nullable site))handler;
/// YES for a popup window an extension opened (kept by the stray page handling).
+ (BOOL)isExtensionWindow:(NSWindow *)window;
/// YES for the Chrome-style window hosting one of Pesto's own browsers.
+ (BOOL)isPageWindow:(NSWindow *)window;
/// YES while a page's focused password field holds macOS Secure Input for Pesto (Chromium's lock; the
/// system turns it on only while Pesto is the active app), for pesto://debug?secureInput= (bug-511).
@property (class, nonatomic, readonly) BOOL holdsSecureInput;
/// Lets one of Chromium's Picture in Picture windows show over another app's full-screen Space,
/// as Arc's non-activating PiP panel does (bug-206). Chromium only makes it join every desktop Space.
+ (void)floatOverFullScreenSpaces:(NSWindow *)window;
/// "shown=<n> away=<n> animated=<n>": the page and DevTools windows Chromium has shown, how many of
/// them it showed off every Pesto window that was on screen, and how many macOS animates in and out
/// (bug-354), for pesto://debug?pageWindows=. On the engine it goes on with
/// "chrome=<n> chrome-away=<n> last-away=<class@x,y,wxh|none>": every window of Chromium's views ordered
/// onto the screen, the ones that came up off every Pesto window, and the last of those (bug-774).
@property (class, nonatomic, readonly) NSString *pageWindowsReadout;
/// "element=<0|1> shown=<0|1>" per profile's hidden Browser on the engine: whether Chrome finds the browser element its
/// Settings look for, for pesto://debug?hostBrowserView=.
@property (class, nonatomic, readonly) NSString *pageHostBrowserViewReadout;
/// "pesto=<0|1> active=<0|1>" per profile's hidden Browser on the engine: whether the Pesto window it rides along with is
/// key or main in the active app, and whether Chrome paints it (and the bubbles on it) as active, for
/// pesto://debug?hostPaintsActive= (bug-1595).
@property (class, nonatomic, readonly) NSString *pageHostPaintsActiveReadout;
/// Scenarios only: hides (or shows again) each hidden Browser's view, so Chrome finds no browser element, as on the
/// Mac where Clear browsing data's Cancel crashed.
+ (void)setPageHostBrowserViewsHidden:(BOOL)hidden;
/// Scenarios only: a renderer process started inside the notice that the one before it ended, before Chrome's
/// extensions system heard of the end; it CHECKed once that process launched (0.1.52 and 0.1.54 crash reports).
/// Its steps go to Chrome's log ("renderer reuse: …").
+ (void)reuseRendererInsideExitNotice;
+ (NSString *)chromiumVersion;
/// YES when the browser-level DevTools pipe is up (it needs fds 3/4 free at start-up).
+ (BOOL)hasBrowserDevTools;
/// Browser-level DevTools protocol call (Target.*, Extensions.*) over the private pipe.
+ (void)sendBrowserDevToolsMethod:(NSString *)method params:(NSString *)params
                       completion:(void (^)(NSString * _Nullable result, NSString * _Nullable error))completion;
/// A GET made by the browser itself with a profile's cookies (nil is Default), as a
/// page of that profile would make it: how Arc's and Dia's live folders read github.com
/// with the user's own session. The completion gets the HTTP status (0 when the request
/// failed), the URL after redirects, the MIME type and the body as UTF-8, on the main queue.
+ (void)fetchURL:(NSString *)url headers:(nullable NSDictionary<NSString *, NSString *> *)headers
     profilePath:(nullable NSString *)profilePath
      completion:(void (^)(NSInteger status, NSString *finalURL, NSString *mimeType, NSString *body))completion;
+ (void)fetchPluginURL:(NSString *)url headers:(nullable NSDictionary<NSString *, NSString *> *)headers
          profilePath:(nullable NSString *)profilePath
           completion:(void (^)(NSInteger status, NSString *finalURL, NSString *mimeType, NSString *body))completion;
/// Same, inside an attached target's session (Target.attachToTarget with flatten).
+ (void)sendBrowserDevToolsMethod:(NSString *)method params:(NSString *)params sessionID:(nullable NSString *)sessionID
                       completion:(void (^)(NSString * _Nullable result, NSString * _Nullable error))completion;
/// Protocol events from the pipe: method, params JSON, and the session they belong to.
+ (void)setBrowserDevToolsEventHandler:(nullable void (^)(NSString *method, NSString *params, NSString * _Nullable sessionID))handler;
/// A profile's `extensions.settings` pref as Chromium holds it now (nil profilePath is
/// Default), as JSON. Chromium writes it to Preferences ~10 s after a change. nil until
/// that profile has loaded.
+ (nullable NSString *)extensionSettingsForProfile:(nullable NSString *)profilePath;
/// Tab animations started in the tab strips of the (never shown) windows that hold Pesto's pages, since launch
/// (crash-tab-close-animation: they don't animate).
+ (NSInteger)pageHostTabAnimations;
/// A system zone's block freed while that zone is out of the zone table, as PartitionAlloc moving its zone first at
/// load leaves it (crash-allocator-zone-swap-race). Says what happened.
+ (NSString *)debugFreeWhileDefaultZoneMoves;
/// A file stream let go with its file open, and the task that would close it deleted unrun, as the thread pool does at
/// quit (crash-quit-file-guard: macOS killed Pesto for closing a descriptor the stream guarded). Says what happened.
+ (NSString *)debugFileStreamCloseDropped;
/// Shared extensions (bug-595): by profile folder name ("Default", "Profile <id>"), the extensions Pesto
/// keeps installed there. Chrome can't remove them then (chrome://extensions has no Remove, chrome.management.uninstall
/// and the Web Store's "Remove from Chrome" are refused) and chrome://extensions says "Managed by Pesto". Replaces the
/// whole map; a profile that loads later takes its list as it loads.
+ (void)setManagedExtensionIDs:(NSDictionary<NSString *, NSArray<NSString *> *> *)idsByProfile;
/// Installs a Chrome Web Store extension in a loaded profile (nil profilePath is Default), as Pesto.installFromWebStore
/// does in a page's: the store's signed CRX, no prompt, and the store's version may not ask for more than
/// `manifestJSON` (the copy the person has). The completion gets nil once it is installed (or already was), else why
/// not, on the main queue. This doesn't load the profile.
+ (void)installWebStoreExtension:(NSString *)extensionID manifest:(NSString *)manifestJSON
                     profilePath:(nullable NSString *)profilePath
                      completion:(void (^)(NSString * _Nullable error))completion;
/// Uninstalls an extension from a loaded profile (nil profilePath is Default) with its data, as chrome://extensions'
/// Remove does, without asking. NO when the profile hasn't loaded (this doesn't load it), the extension isn't there,
/// or a policy keeps it: take it out of setManagedExtensionIDs first.
+ (BOOL)uninstallExtension:(NSString *)extensionID profilePath:(nullable NSString *)profilePath
    NS_SWIFT_NAME(uninstallExtension(_:profilePath:));
/// Shared extensions whose data comes from one profile (bug-595's follow-up): by extension ID, a dictionary
/// with "home" (the profile folder it was set up in) and "profiles" (the folders sharing it, home among them). In those
/// profiles the extension's chrome.storage.local and .sync read and write the home's, and storage.onChanged reaches it
/// in all of them; websites' cookies and logins stay each profile's own. Replaces the whole map.
+ (void)setSharedExtensionStorage:(NSDictionary<NSString *, NSDictionary<NSString *, id> *> *)homes;
/// Turns an extension on or off in a loaded profile (nil profilePath is Default), as chrome://extensions' switch does.
/// NO when the profile hasn't loaded (this doesn't load it) or the extension isn't there.
+ (BOOL)setExtensionEnabled:(NSString *)extensionID enabled:(BOOL)enabled profilePath:(nullable NSString *)profilePath
    NS_SWIFT_NAME(setExtensionEnabled(_:enabled:profilePath:));
/// A profile's pref as Chromium holds it now (nil profilePath is Default), as JSON: how Pesto reads
/// `default_search_provider_data.template_url_data`, the engine chrome://settings/searchEngines
/// made the default. nil until that profile has loaded.
+ (nullable NSString *)preference:(NSString *)name forProfile:(nullable NSString *)profilePath;
/// Sets a profile's pref to a JSON value, as chrome://settings would. NO when the profile hasn't
/// loaded, a policy holds the pref, or the value isn't one it takes.
+ (BOOL)setPreference:(NSString *)name json:(NSString *)json forProfile:(nullable NSString *)profilePath;
/// Puts a profile's pref back to Chromium's default (PrefService::ClearPref). NO when the profile hasn't
/// loaded, a policy holds the pref, or Chromium has no pref of that name.
+ (BOOL)resetPreference:(NSString *)name forProfile:(nullable NSString *)profilePath;
/// The sites a profile lets open a kind of link (navigator.registerProtocolHandler: Gmail for mailto:, bug-1103),
/// as chrome://settings/handlers lists them: the allowed ones by scheme, then the ones turned down. Each row: scheme,
/// url (the site's address, %s for the link), host, isDefault (links of that kind go to it), blocked (turned down: it
/// doesn't ask again). nil profilePath is Default. Empty when the profile hasn't loaded.
+ (NSArray<NSDictionary<NSString *, id> *> *)linkHandlersForProfile:(nullable NSString *)profilePath;
/// Forgets a row of linkHandlersForProfile: an allowed site stops opening that kind of link, a turned-down one may ask
/// again. NO when the profile hasn't loaded or the row isn't there.
+ (BOOL)removeLinkHandler:(NSString *)scheme url:(NSString *)url blocked:(BOOL)blocked
              profilePath:(nullable NSString *)profilePath NS_SWIFT_NAME(removeLinkHandler(_:url:blocked:profilePath:));
/// The profile's Chromium history (nil profilePath is Default) searched for `text`, as Arc's command bar asks
/// the profile's HistoryService (bug-730): every page whose title or address has a word starting with each
/// typed word, the most recently visited first, at most `maxCount`. Each row: url, title, visitCount, typedCount,
/// lastVisit (seconds since 1970). On the main queue; empty when the profile hasn't loaded (this doesn't load it)
/// or a newer search started before this one ran.
+ (void)searchHistory:(NSString *)text profilePath:(nullable NSString *)profilePath maxCount:(NSInteger)maxCount
           completion:(void (^)(NSArray<NSDictionary<NSString *, id> *> *rows))completion;
/// Deletes the page at `url` from the profile's Chromium history (nil profilePath is Default), every visit, as
/// Arc's command bar Delete Suggestion does (bug-779). NO when the profile hasn't loaded or `url` isn't an
/// address; this doesn't load the profile.
+ (BOOL)deleteHistoryURL:(NSString *)url profilePath:(nullable NSString *)profilePath;
/// Pesto's sidebar in the profile's Chrome bookmarks (nil profilePath is Default; SidebarBookmarks in PestoCore), so
/// chrome://bookmarks lists its spaces, folders and pinned tabs and its Export writes them: `folders` is
/// SidebarBookmarks.plist's tree, kept in the profile's bookmarks bar ahead of bookmarks made in Chrome, which stay as
/// they are. A profile that hasn't loaded takes it when it loads; this doesn't load one. Only the Chromium engine.
+ (void)setSidebarBookmarks:(NSArray<NSDictionary<NSString *, id> *> *)folders profilePath:(nullable NSString *)profilePath;
/// The profile's bookmarks bar for pesto://debug, a line a bookmark ("<indent><title> <url>", "<title>/" for a folder,
/// " *" after one that is Pesto's); nil while the profile or its bookmarks haven't loaded. Only the Chromium engine.
+ (nullable NSString *)sidebarBookmarksOutlineForProfile:(nullable NSString *)profilePath;
/// Brings another browser's whole history into the profile's Chromium history (nil profilePath is Default), as Arc's
/// import fills its profiles' history (bug-1726, bug-1761): the rows `query` reads from the SQLite file at `database`
/// (url, title, visit_count, typed_count, last_visit_time in Chromium's microseconds since 1601), a batch per turn of
/// the history thread, so ⌘T keeps answering and nothing waits on it. Pages the history has already stay as they are,
/// so running it again adds nothing. Loads the profile if it hasn't. `completion` on the main queue with the pages
/// added, -1 when the file can't be read or the profile has no history, -2 when the engine isn't up or Pesto is
/// quitting (try again later); it never runs when Pesto quits while the history takes the rows.
+ (void)importHistoryFrom:(NSString *)database query:(NSString *)query profilePath:(nullable NSString *)profilePath
               completion:(void (^)(NSInteger added))completion;
/// Whether a profile (nil is Default) has loaded in this session: 2 ready, 1 loading (its prefs are being
/// read), 0 not asked for, so nothing in this process has its Preferences file open.
+ (NSInteger)loadStateOfProfile:(nullable NSString *)profilePath;
/// The sites installed as apps in a loaded profile (nil is Default): id, name, startURL, scope (bug-470).
+ (NSArray<NSDictionary<NSString *, id> *> *)installedAppsForProfile:(nullable NSString *)profilePath;
/// Removes an installed app and its launcher. `completion` (main queue) says whether it went.
+ (void)uninstallApp:(NSString *)appID profilePath:(nullable NSString *)profilePath
          completion:(void (^)(BOOL removed))completion;
/// Asked for a link clicked in an installed app's window to a page outside the app (url, the app's scope, its profile
/// folder): YES when Pesto opened it itself, which stops it in the app. nil keeps every link in the app.
+ (void)setInstalledAppLinkHandler:(nullable BOOL (^)(NSString *url, NSString *scope, NSString *profile))handler;
/// Opens an installed app in its window. NO when the profile hasn't loaded or has no such app.
+ (BOOL)launchApp:(NSString *)appID profilePath:(nullable NSString *)profilePath;
/// Called on the main queue with a profile's path once it has loaded (not Default, which loads first).
+ (void)setProfileLoadedHandler:(nullable void (^)(NSString *profilePath))handler;
/// Scenarios: loads Chrome's System profile, as its profile picker does (Manage profiles, a locked profile); the
/// completion gets "system" once it has loaded and every observer of new profiles has run.
+ (void)loadSystemProfile:(void (^)(NSString *answer))completion;
/// Called on the main queue after a loaded profile's `extensions.settings` changed: an
/// extension installed, enabled, disabled or removed.
+ (void)setExtensionSettingsChangeHandler:(nullable void (^)(void))handler;
@end

/// NSApplication subclass Chrome's framework requires (PESTO_APPLICATION_SUPERCLASS above). Set as
/// NSPrincipalClass and created with +sharedApplication before anything else.
PESTO_EXPORT @interface PestoApplication : PESTO_APPLICATION_SUPERCLASS
/// How many requests to bring Pesto to the front, made while it was in the background, went
/// through (a background test copy counts them, then refuses them all).
@property (class, readonly) NSInteger backgroundActivations;
@end

/// `[parent addChildWindow:child ordered:place]` and `[child orderFront:nil]`, with an Objective-C exception AppKit
/// raises while it orders the windows caught: on a macOS 27.0 beta a remote view threw there as Pesto's Picture in
/// Picture overlay went on, and Pesto quit (crash-pip-attach-exception). Swift can't catch it. Returns the exception's
/// name and reason, or nil when nothing threw, also when the throw was caught by the patched addChildWindow below.
/// Implemented in ChildWindowAttach.m, which both engines build.
FOUNDATION_EXTERN NSString *_Nullable PestoAttachChildWindow(NSWindow *parent, NSWindow *child, NSWindowOrderingMode place)
    NS_SWIFT_NAME(pestoAttachChildWindow(_:_:ordered:));

/// Calls `original`, NSWindow's own `addChildWindow:ordered:`, with an exception AppKit raises while it orders the
/// parent's group caught, and returns its name and reason (nil when nothing threw). AppKit orders every window of the
/// group again on each attach; on macOS 27.0 a sheet's remote view (ViewBridge's NSRemoteView, in an open or save
/// panel) threw there, whichever child was going on, and Pesto quit (crash-child-window-attach-exception). The patched
/// addChildWindow (DockedWindowAccessibility) calls this, so every attach in the process, Chrome's included, is caught.
/// The child is then the parent's but not on screen.
FOUNDATION_EXTERN NSString *_Nullable PestoCallAttachChildWindow(IMP original, NSWindow *parent, NSWindow *_Nullable child,
                                                               NSInteger place)
    NS_SWIFT_NAME(pestoCallAttachChildWindow(_:_:_:_:));

/// Crash reports name the Objective-C exception that stopped Pesto (crash-window-layout-exception): takes over AppKit's
/// +[NSApplication _crashOnException:] and ends the app with the exception's name, reason and thrown-at frames as its
/// termination reason, which macOS puts in the report (`termination.reasons`). NO when AppKit's method is missing or
/// changed, and nothing is taken over. Implemented in ExceptionDiagnostics.m, which both engines build.
FOUNDATION_EXTERN BOOL PestoInstallExceptionDiagnostics(void) NS_SWIFT_NAME(pestoInstallExceptionDiagnostics());

/// The text the crash report gets for `exception`: name, reason (400 characters at most), and the frames from the one
/// that raised as image+offset, as many whole ones as fit in 1023 bytes.
FOUNDATION_EXTERN NSString *PestoFatalExceptionDescription(NSException *exception)
    NS_SWIFT_NAME(pestoFatalExceptionDescription(_:));

/// Keeps `exception`'s text for the termination reason, and writes it to stderr.
FOUNDATION_EXTERN void PestoRecordFatalException(NSException *exception) NS_SWIFT_NAME(pestoRecordFatalException(_:));

/// The text kept for the termination reason (NULL before any exception was recorded).
FOUNDATION_EXTERN const char *_Nullable PestoRecordedFatalException(void) NS_SWIFT_NAME(pestoRecordedFatalException());

NS_ASSUME_NONNULL_END
