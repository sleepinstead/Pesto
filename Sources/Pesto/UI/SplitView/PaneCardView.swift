import AppKit
import PestoEngine
import SwiftUI

/// One content pane: Arc's rounded card with its toolbar strip on top and the
/// page below (ARCUI.SplitViewContentPaneView + Arc.WindowContentViewController).
/// A pane without a page (Arc's "Search or Enter URL…" pane) is a translucent
/// tinted card with nothing but the toolbar.
final class PaneCardView: NSView {
    private(set) var tabID: UUID
    /// The pane's toolbar (PaneToolbarView); it follows the card's tab itself.
    let toolbarHost: NSView
    /// Where the Chromium view lives (or where the page window is positioned).
    let webArea = PagePlace()
    let pageTopGrabber = WindowContentGrabber()
    /// Chrome's bars over the page, which Pesto draws for the Chromium engine (PageInfoBar): above the page, which
    /// gets the rest of the web area.
    let infoBarStrip = InfoBarStrip()
    /// Hairline under the toolbar when the pane has no page (Arc draws it on the tinted card).
    /// The card behind the toolbar, in the toolbar's colour. A card with a page paints nothing else:
    /// under the page window's anti-aliased corners any fill of the card's shape shows as a light rim.
    private let toolbarBackground = NSView()
    /// The page's stand-in fill under the page window, inset from the card's rounded edges: the
    /// page window's corners are anti-aliased, so a fill reaching the card's edge showed through
    /// them as a light rim in every rounded corner.
    private let pageBackground = PagePlace()
    /// The same fill between the rounded corners, edge to edge like the toolbar above it: the page's straight
    /// edges have no anti-aliased pixels to show a rim through, and an inset there left a 1 pt strip of sidebar
    /// down both sides until the page painted (PageFill).
    private let pageSides = PagePlace()
    var showToolbar = true { didSet { needsLayout = true } }
    /// Settings ▸ Tabs ▸ "Hide the toolbar until the pointer reaches the top of the page"
    /// (ToolbarAutoHide): the bar takes no room above the page. It floats over the page's top
    /// edge, slid out of the card until `toolbarRevealed`. A card without a page keeps its bar,
    /// which is all it has.
    var floatsToolbar = false {
        didSet {
            guard floatsToolbar != oldValue else { return }
            if !floatsToolbar { toolbarRevealed = false }
            needsLayout = true
        }
    }
    private(set) var toolbarRevealed = false
    /// The floating bar on its way out of sight, seen until it is there.
    private var toolbarLeaves = false
    /// The no-wait setting keeps the slide in both directions but makes it quick.
    var toolbarQuickSlide = false
    /// Whether the bar floats right now: asked to, and there is a page to float over.
    var toolbarIsFloating: Bool { floatsToolbar && showToolbar && hasPage }
    /// What the bar takes from the top of the card: its height, or nothing while it floats or is hidden.
    var barInset: CGFloat { showToolbar && !toolbarIsFloating ? toolbarHeight : 0 }
    /// What this pane's header override banner (or collapsed strip) takes from the top of its card for a given size.
    /// A line under the floating bar, which has the page behind it instead of an edge of its own.
    private let floatingEdge = NSView()
    var toolbarHeight: CGFloat = PestoMetrics.toolbarHeight {
        didSet { if toolbarHeight != oldValue { needsLayout = true; onToolbarHeightChange?() } }
    }
    /// The shell lays the page windows out again when the bar's height changes.
    var onToolbarHeightChange: (() -> Void)?
    /// Reader over the page (bug-1202, ReaderOverlayView): the page area's frame, under the bar. The tab's, so a card that
    /// moves to another tab or a split leaves it to the card that shows that tab now.
    var reader: NSView? {
        didSet {
            guard reader !== oldValue else { return }
            if let oldValue, oldValue.superview === self { oldValue.removeFromSuperview() }
            if let reader { addSubview(reader, positioned: .above, relativeTo: infoBarStrip) }
            needsLayout = true
        }
    }
    /// Arc's developer bar (PaneToolbarView): its colour behind the bar, and its 40 pt height.
    var developerBar: NSColor? {
        didSet {
            guard developerBar != oldValue else { return }
            toolbarHeight = developerBar == nil ? PestoMetrics.toolbarHeight : PestoMetrics.developerToolbarHeight
            refreshBackground()
        }
    }
    var cornerRadius: CGFloat = PestoMetrics.contentCornerRadius {
        didSet {
            layer?.cornerRadius = cornerRadius
            ring.layer?.cornerRadius = cornerRadius
            needsLayout = true
            syncShadow()
            applyCornerRadii()
        }
    }
    /// The card's corners one by one where the window's differ (macOS 27, a window by a rounded screen corner, bug-1819):
    /// the corner there stays concentric with the window's. nil up to macOS 26, where `cornerRadius` is every corner.
    var cornerRadii: WindowCorners? {
        didSet { if cornerRadii != oldValue { applyCornerRadii() } }
    }

    private func applyCornerRadii() {
        guard let layer, cornerRadii != nil || LayerCorners.hasMask(layer) else { return }
        LayerCorners.apply(layer, radii: cornerRadii ?? WindowCorners(uniform: Double(cornerRadius)), flipped: isFlipped)
    }
    /// The page's fill as the window's blur sees it (bug-1402): its frame in this card, a corner radius at least the card's
    /// (the fill sits inside the card's round), and whether it hides what is behind it. A card without a page, a page of
    /// Pesto's own that lets the backdrop through (an Easel), a hidden or fading fill: not opaque.
    var backdropCover: BackdropCutout.Fill {
        let fill = pageBackground.layer
        let opaque = hasPage && !pageBackground.isHidden && pageBackground.alphaValue == 1 && alphaValue == 1
            && (fill?.opacity ?? 0) == 1 && (fill?.backgroundColor?.alpha ?? 0) >= 1
        return .init(frame: pageBackground.frame, cornerRadius: Double(max(cornerRadius, fill?.cornerRadius ?? 0)), opaque: opaque)
    }
    /// Told when the fill's colour or frame changes, so the window's blur follows it at once.
    var onBackdropCoverChange: (() -> Void)?

    /// The home page in this card (a window with no tab, or a lone New Tab): the card takes the empty window's veil
    /// and the page lies over the page area, under the toolbar (PestoCore HomePage).
    var homeView: NSView? {
        didSet {
            guard homeView !== oldValue else { return }
            if oldValue?.superview === self { oldValue?.removeFromSuperview() }
            if let homeView { addSubview(homeView, positioned: .above, relativeTo: webArea) }
            refreshBackground()
            needsLayout = true
        }
    }
    /// Whether a card with no page is drawn light: Arc's appearance (the space's Light or Dark, macOS on Auto), as
    /// the empty card's veil follows it (bug-669).
    var emptyCardIsLight: Bool {
        IncognitoLook.cardLight(ground.appearance, systemDark: SystemAppearance.shared.isDark,
                                forcedDark: SystemAppearance.shared.forcedDark, incognito: incognito)
    }
    /// A card in an Incognito window: with no page it stays dark under View ▸ Appearance ▸ Light, as Arc's (bug-1702).
    var incognito = false {
        didSet { if incognito != oldValue { refreshBackground() } }
    }
    /// The dark veil the home page's card takes with New Tab ▸ Home Page on a dark appearance (PestoCore
    /// HomePage.dimsCard): how much #121212 lies over the space's colour. Nil keeps Arc's empty card.
    var homeDim: Double? { didSet { if homeDim != oldValue { refreshBackground() } } }
    private var dimsHome: Bool { homeView != nil && homeDim != nil }
    /// White page card, or Arc's tinted translucent empty pane.
    var hasPage = true { didSet { syncEmptyClick(); refreshBackground(); syncShadow(); if floatsToolbar, hasPage != oldValue { needsLayout = true } } }
    var isDark = false { didSet { refreshBackground() } }
    /// A click on a card with no page and no home page: the command bar opens for it.
    var onEmptyClick: ((UUID) -> Void)? { didSet { syncEmptyClick() } }
    private func syncEmptyClick() {
        webArea.onClick = hasPage || onEmptyClick == nil ? nil : { [weak self] in
            guard let self, self.homeView == nil else { return }
            self.onEmptyClick?(self.tabID)
        }
    }
    /// The space's Auto, Light or Dark and how light its colours are: what Arc's card with no tab follows (bug-669).
    var ground: (appearance: String, lightness: Double) = ("auto", 0.5) {
        didSet {
            guard ground != oldValue else { return }
            // A Space shown another way (a click, a shortcut, after a swipe that went on into the Library) owns
            // the card again: a held swipe's veil doesn't outlive it, and a running settle retargets to its tint.
            swipedNoTabVeil = nil
            refreshNoTabGround()
        }
    }
    private var swipedNoTabVeil: CGFloat?
    private static let veilSettleKey = "spaceVeilSettle"

    static func noTabVeil(for ground: (appearance: String, lightness: Double), incognito: Bool) -> CGFloat {
        CGFloat(CardVeil.noTabCard(light: IncognitoLook.cardLight(ground.appearance,
                                                                 systemDark: SystemAppearance.shared.isDark,
                                                                 forcedDark: SystemAppearance.shared.forcedDark,
                                                                 incognito: incognito)))
    }

    /// A veil's colour: white, or black for a negative one (CardVeil.ink).
    private static func veilColor(_ veil: CGFloat) -> CGColor {
        let ink = CardVeil.ink(Double(veil))
        return NSColor(srgbRed: ink.white, green: ink.white, blue: ink.white, alpha: ink.alpha).cgColor
    }

    /// The empty card rides the same swipe as the gradient under it, not the queued store update.
    func trackNoTabVeil(_ alpha: CGFloat) {
        guard swipedNoTabVeil != alpha else { return }
        layer?.removeAnimation(forKey: Self.veilSettleKey)
        swipedNoTabVeil = alpha
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        setCardVeil(alpha)
        CATransaction.commit()
    }

    func settleNoTabVeil(to ground: (appearance: String, lightness: Double), velocity: Double) {
        guard let last = swipedNoTabVeil else { return }
        let target = Self.noTabVeil(for: ground, incognito: incognito)
        // Update the ground while the swipe still owns the visible veil. The later window refresh
        // sees this same ground, so it cannot change the brightness a second time.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.ground = ground
        swipedNoTabVeil = nil
        setCardVeil(target)
        animateNoTabVeil(from: last, to: target, velocity: velocity)
        CATransaction.commit()
    }

    /// A keyboard or dock switch can land another Space before the swipe's spring has finished.
    /// Retarget from what's on screen, rather than finishing at the old tint and then jumping.
    private func refreshNoTabGround() {
        guard tabID == ShellView.noTabID, !hasPage, swipedNoTabVeil == nil,
              let layer, let spring = layer.animation(forKey: Self.veilSettleKey) as? CASpringAnimation,
              let oldTarget = Self.veilAlpha(spring.toValue),
              let start = Self.veilAlpha(spring.fromValue) else {
            refreshBackground()
            return
        }
        let target = Self.noTabVeil(for: ground, incognito: incognito)
        let shown = Self.veilAlpha(layer.presentation()?.backgroundColor) ?? start
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        refreshBackground()
        if target != oldTarget { animateNoTabVeil(from: shown, to: target, velocity: 0) }
        CATransaction.commit()
    }

    private func animateNoTabVeil(from: CGFloat, to: CGFloat, velocity: Double) {
        layer?.removeAnimation(forKey: Self.veilSettleKey)
        // The dimmed home card keeps its own veil through a swipe: a white spring would flash over it.
        guard from != to, !dimsHome else { return }
        let spring = CASpringAnimation(perceptualDuration: SidebarSpring.response, bounce: 0)
        spring.keyPath = "backgroundColor"
        spring.fromValue = Self.veilColor(from)
        spring.toValue = Self.veilColor(to)
        spring.initialVelocity = velocity
        spring.duration = spring.settlingDuration
        layer?.add(spring, forKey: Self.veilSettleKey)
    }

    private static func veilAlpha(_ value: Any?) -> CGFloat? {
        guard let value, CFGetTypeID(value as CFTypeRef) == CGColor.typeID else { return nil }
        let color = value as! CGColor
        return (color.components?.first ?? 1) < 0.5 ? -color.alpha : color.alpha
    }

    private func setCardVeil(_ alpha: CGFloat) {
        if !hasPage, dimsHome, let homeDim {
            let ink = CGFloat(HomePage.dimmedCard.ink)
            layer?.backgroundColor = NSColor(srgbRed: ink, green: ink, blue: ink, alpha: CGFloat(homeDim)).cgColor
            return
        }
        layer?.backgroundColor = hasPage ? NSColor.clear.cgColor : Self.veilColor(alpha)
    }

    /// The page's own background ("#RRGGBB"; Arc's canvas until it reports one). The page window
    /// trails the card by a frame or more while the window is resized quickly, and a page that is
    /// loading has not painted yet; in those gaps the page area must look like the page, not
    /// like a white card.
    var pageColor: String? { didSet { refreshBackground() } }
    /// The canvas follows the appearance pages get (the app's), not the space theme's.
    private var appearanceObservation: NSKeyValueObservation?
    /// The toolbar's colour (ToolbarColor: the page's, else the tab's last, else white). A white backing
    /// under a dark bar shows through the bar's anti-aliased left edge as a 1px light line.
    var toolbarColor: String? { didSet { refreshBackground() } }
    /// While a pane is being dragged open/closed its page keeps its last size.
    var frozenWebBounds: NSRect? { didSet { if frozenWebBounds == nil { frozenPageInWindow = nil } } }
    /// The page's final frame in the window while the sidebar slides. Cleared with `frozenWebBounds`.
    var frozenPageInWindow: NSRect?
    /// While the card opens or shuts: where all of it is, in its superview. Its page and its bar stand still there, at that
    /// size, and the card shows the part it covers.
    var opensTo: NSRect? { didSet { if opensTo != oldValue { needsLayout = true } } }
    /// How much bigger than its area the page is laid out while the card grows (SplitPaneMotion.lead).
    var lead = CGSize.zero { didSet { if lead != oldValue { needsLayout = true } } }
    private var landing: SplitLandingView?
    /// The card on its way out keeps its last look: a closed tab's page is gone before it.
    func freezeLook() {
        guard let picture = WindowColourProbe.picture(of: self) else { return }
        let v = NSView(frame: bounds)
        v.wantsLayer = true
        v.layer?.contents = picture
        v.autoresizingMask = []
        for s in subviews { s.isHidden = true }
        look = v
        addSubview(v)
    }
    private var look: NSView?
    /// The card opens from a dragged tab's, `content`, which dissolves over it.
    func land(_ content: NSImage) {
        landing?.removeFromSuperview()
        let v = SplitLandingView(content)
        addSubview(v, positioned: .above, relativeTo: ring)
        landing = v
    }
    /// How far the card has come in, 0 to 1.
    func landed(_ shown: CGFloat) {
        guard let landing else { return }
        landing.alphaValue = 1 - shown
        alphaValue = 1
        guard shown >= 1 else { return }
        landing.removeFromSuperview()
        self.landing = nil
    }
    /// Where the page goes inside its area while the engine's DevTools frontend fills it (EmbeddedDevTools).
    var devToolsPlaceholder: DevToolsPlaceholder? { didSet { if oldValue != devToolsPlaceholder { needsLayout = true } } }
    var pageBounds: NSRect {
        if let f = frozenPageInWindow, window != nil { return webArea.convert(f, from: nil) }
        if let f = opensTo { return NSRect(x: f.minX - frame.minX, y: f.minY - frame.minY, width: f.width, height: max(0, f.height - barInset)) }
        if let frozenWebBounds { return frozenWebBounds }
        let area = webArea.bounds
        return NSRect(x: area.minX, y: area.minY - lead.height, width: area.width + lead.width, height: area.height + lead.height)
    }
    /// The page is on screen in another window: Arc keeps the tab selected here and shows a
    /// blurred snapshot of it (BlurredItemContent) until this window is used again.
    var elsewhereSnapshot: NSImage? {
        didSet {
            guard elsewhereSnapshot !== oldValue else { return }
            elsewhereView.layer?.contents = elsewhereSnapshot.flatMap(Self.blurred)
        }
    }
    var showsElsewhere = false { didSet { elsewhereView.isHidden = !showsElsewhere && videoAway == nil } }
    private let elsewhereView = PagePlace()
    /// Settings ▸ Advanced ▸ "Full-screen videos in their own Space": the tab's page is full screen on a Space of its
    /// own. The card shows its blurred snapshot, as for a page in another window, and this over it (VideoSpaceStandIn).
    var videoAway: NSView? {
        didSet {
            guard videoAway !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let videoAway { addSubview(videoAway, positioned: .above, relativeTo: webArea) }
            elsewhereView.isHidden = !showsElsewhere && videoAway == nil
            needsLayout = true
        }
    }
    /// Over the blurred snapshot while another window has the page (ElsewhereStandIn): it says where the page is.
    var elsewhereCard: NSView? {
        didSet {
            guard elsewhereCard !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let elsewhereCard { addSubview(elsewhereCard, positioned: .above, relativeTo: webArea) }
            needsLayout = true
        }
    }
    /// A 2 pt ring over the card's rounded edge: round the pane a dragged tab would replace, and yellow round a page a call
    /// shares. nil = none.
    var focusRing: NSColor? { didSet { if focusRing != oldValue { refreshRing() } } }
    /// The hairline round a split's pane (Dia, SplitPaneLook.border), under a ring. nil = none.
    var paneBorder: NSColor? { didSet { if paneBorder != oldValue { refreshRing() } } }
    private func refreshRing() {
        ring.isHidden = focusRing == nil && paneBorder == nil
        ring.layer?.borderWidth = focusRing == nil ? CGFloat(SplitPaneLook.borderWidth) : 2
        ring.layer?.borderColor = (focusRing ?? paneBorder)?.cgColor
    }
    private let ring = FocusRingView()
    /// Arc's shadow under a page card (bug-178): a sibling behind the card in its superview,
    /// on the card's frame and alpha. The window's card with no tab casts it too, as Arc's does (PestoCore
    /// CardVeil). Off for an empty pane's card and square cards.
    private let shadowView = CardShadowView()
    var castsShadow = false { didSet { syncShadow() } }
    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        if let superview {
            if shadowView.superview !== superview { superview.addSubview(shadowView, positioned: .below, relativeTo: self) }
        } else {
            shadowView.removeFromSuperview()
            pageTopGrabber.removeFromSuperview()
        }
        syncShadow()
    }

    override func setFrameOrigin(_ newOrigin: NSPoint) { super.setFrameOrigin(newOrigin); syncShadow() }
    override func setFrameSize(_ newSize: NSSize) { super.setFrameSize(newSize); syncShadow() }
    override var alphaValue: CGFloat { didSet { shadowView.alphaValue = alphaValue } }
    override var isHidden: Bool { didSet { syncShadow() } }

    private func syncShadow() {
        let on = castsShadow && (hasPage || tabID == ShellView.noTabID) && cornerRadius > 0 && !isHidden && superview != nil
        shadowView.isHidden = !on
        guard on else { return }
        shadowView.cornerRadius = cornerRadius
        let f = frame.insetBy(dx: -CardShadowView.pad, dy: -CardShadowView.pad)
        if shadowView.frame != f { shadowView.frame = f }
    }

    /// The card shows another tab now (a tab switch with one pane before and after): the same
    /// card and toolbar follow it.
    func retarget(to id: UUID) {
        tabID = id
        PageCaptures.clearFreeze(in: webArea)
        (toolbarHost as? PaneToolbarView)?.paneTabID = id == ShellView.noTabID ? nil : id
        frozenWebBounds = nil
        videoAway = nil
        elsewhereCard = nil
        showsElsewhere = false
        elsewhereSnapshot = nil
        needsLayout = true
    }

    init(tabID: UUID, toolbar: NSView) {
        self.tabID = tabID
        toolbarHost = toolbar
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        webArea.wantsLayer = true
        webArea.autoresizesSubviews = false
        pageBackground.wantsLayer = true
        pageBackground.layer?.cornerCurve = .continuous
        pageSides.wantsLayer = true
        toolbarBackground.wantsLayer = true
        floatingEdge.wantsLayer = true
        floatingEdge.isHidden = true
        elsewhereView.wantsLayer = true
        elsewhereView.layer?.contentsGravity = .resizeAspectFill
        elsewhereView.layer?.cornerCurve = .continuous
        elsewhereView.layer?.masksToBounds = true
        elsewhereView.isHidden = true
        addSubview(pageSides)
        addSubview(pageBackground)
        addSubview(elsewhereView)
        addSubview(webArea)
        addSubview(infoBarStrip)
        addSubview(toolbarBackground)
        addSubview(floatingEdge)
        addSubview(toolbarHost)
        ring.isHidden = true
        ring.layer?.cornerRadius = cornerRadius
        addSubview(ring)
        refreshBackground()
        appearanceObservation = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.refreshBackground() }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// The ring stays the topmost view: the shell docks DevTools into the focused card later.
    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        if subview !== ring, !(subview is SplitLandingView), ring.superview === self { addSubview(ring, positioned: .above, relativeTo: nil) }
    }

    private func refreshBackground() {
        let noTab = tabID == ShellView.noTabID || homeView != nil
        // With no tab Arc's card follows its appearance (the space's Light or Dark, macOS on Auto), not how dark the
        // theme reads: white on Light, faint on Dark, a light theme too (bug-669).
        let veil = noTab ? swipedNoTabVeil ?? Self.noTabVeil(for: ground, incognito: incognito)
            : CGFloat(CardVeil.white(noTab: false, dark: isDark))
        setCardVeil(veil)
        let bar = developerBar ?? toolbarColor.map { NSColor(Color(hex: $0)) } ?? .white
        // A page of Pesto's own over the backdrop (an Easel) takes its veil under the toolbar too, as Arc's does.
        let veiled = pageColor == "clear" ? NSColor(white: 0, alpha: 0.5) : bar
        toolbarBackground.layer?.backgroundColor = (hasPage ? veiled : NSColor.clear).cgColor
        // "clear": a page of Pesto's own that lets the window's backdrop through (an Easel, as in Arc).
        let page = pageColor == "clear" ? NSColor.clear : pageColor.map { NSColor(Color(hex: $0)) } ?? PestoBrowser.pageCanvasColor
        pageBackground.layer?.backgroundColor = (hasPage ? page : NSColor.clear).cgColor
        pageSides.layer?.backgroundColor = pageBackground.layer?.backgroundColor
        floatingEdge.layer?.backgroundColor = NSColor(white: 0, alpha: 0.14).cgColor
        onBackdropCoverChange?()
    }

    /// Slides the floating bar out over the page's top, or back out of the card.
    func setToolbarRevealed(_ revealed: Bool, animated: Bool) {
        guard toolbarRevealed != revealed else { return }
        toolbarRevealed = revealed
        toolbarLeaves = false
        guard toolbarIsFloating else { return }
        guard animated, window != nil else { needsLayout = true; layoutSubtreeIfNeeded(); return }
        let frames = barFrames(), way = Glide.Way.spring(.bar(out: revealed, atOnce: toolbarQuickSlide))
        toolbarLeaves = !revealed
        if revealed { toolbarHost.isHidden = false; toolbarBackground.isHidden = false; floatingEdge.isHidden = false }
        Glide.move(toolbarHost, to: frames.bar, way)
        Glide.move(toolbarBackground, to: frames.bar, way)
        Glide.move(floatingEdge, to: frames.edge, way) { [weak self] in
            guard let self, !self.toolbarRevealed else { return }
            self.toolbarLeaves = false
            self.needsLayout = true
        }
    }

    /// Whether the bar can be seen: shown, and inside the card (not put away above it).
    var toolbarInSight: Bool { !toolbarHost.isHidden && bounds.intersects(toolbarHost.frame) }


    /// Where the bar and the line under it sit: at the card's top, or just above it while a
    /// floating bar is put away.
    private func barFrames() -> (bar: NSRect, edge: NSRect) {
        let b = bounds
        let th: CGFloat = showToolbar ? toolbarHeight : 0
        let away = toolbarIsFloating && !toolbarRevealed
        let y = away ? b.height + 1 : b.height - th
        let x = opensTo.map { $0.minX - frame.minX } ?? 0, w = opensTo?.width ?? b.width
        return (NSRect(x: x, y: y, width: w, height: th), NSRect(x: x, y: y - 1, width: w, height: 1))
    }

    override func layout() {
        applyCornerRadii()
        super.layout()
        let b = bounds
        let floating = toolbarIsFloating
        // What the page gives up to the bar; a floating bar lies over the page instead.
        let th: CGFloat = barInset
        let frames = barFrames()
        // A floating bar that is put away is out of sight above the card, which clips it, and takes no
        // clicks there. It isn't hidden: Tab (with Full Keyboard Access) still reaches its buttons, and
        // the shell brings it out for the one that gets the focus (ToolbarAutoHideTracker.focus).
        toolbarHost.isHidden = !showToolbar
        toolbarHost.frame = frames.bar
        let away = floating && !toolbarRevealed && !toolbarLeaves
        toolbarBackground.isHidden = away
        toolbarBackground.frame = frames.bar
        floatingEdge.isHidden = !floating || away
        floatingEdge.frame = frames.edge
        let topInset = th
        webArea.frame = NSRect(x: 0, y: 0, width: b.width, height: max(0, b.height - topInset))
        homeView?.frame = webArea.frame
        // The page window rounds the card's corners itself. Its stand-in fill keeps 1 pt clear of
        // every rounded edge: the same radius on the inset rect stays at least 1 pt inside the
        // page's curve, so the page's edge pixels only ever blend with the gradient behind the card.
        // Between the corners it meets the card's edges (PageFill).
        let rounded = cornerRadius > 0
        let fills = PageFill.frames(page: webArea.frame, cornerRadius: cornerRadius, toolbar: topInset > 0)
        let fill = fills.round
        pageBackground.frame = fill
        pageSides.isHidden = fills.sides == nil
        pageSides.frame = fills.sides ?? .zero
        pageBackground.layer?.cornerRadius = rounded ? cornerRadius : 0
        pageBackground.layer?.maskedCorners = topInset == 0 ? [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
                                                            : [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        elsewhereView.frame = fill
        videoAway?.frame = fill
        elsewhereCard?.frame = fill
        elsewhereView.layer?.cornerRadius = pageBackground.layer?.cornerRadius ?? 0
        elsewhereView.layer?.maskedCorners = pageBackground.layer?.maskedCorners ?? []
        onBackdropCoverChange?()
        let barHeight = min(infoBarStrip.height, webArea.frame.height)
        infoBarStrip.isHidden = barHeight == 0
        infoBarStrip.frame = NSRect(x: webArea.frame.minX, y: webArea.frame.maxY - barHeight, width: webArea.frame.width, height: barHeight)
        var page = pageBounds
        page.size.height = max(0, page.height - barHeight)  // the web area isn't flipped: the bars take its top
        EmbeddedDevTools.place(in: webArea, page: page, placeholder: devToolsPlaceholder)
        reader?.frame = webArea.frame
        ring.frame = b
        landing?.frame = b
        if let look, let f = opensTo { look.frame = NSRect(x: f.minX - frame.minX, y: f.minY - frame.minY, width: f.width, height: f.height) }
    }

    private static let blurContext = CIContext(options: [.cacheIntermediates: false])

    /// The snapshot (the tab switcher's thumbnail of the top of the page), blurred hard enough
    /// that its low resolution doesn't show, cropped back to its own size so the edges stay opaque.
    private static func blurred(_ image: NSImage) -> CGImage? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let input = CIImage(cgImage: cg)
        let radius = Double(cg.width) * 0.03
        guard let filter = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputImageKey: input.clampedToExtent(), kCIInputRadiusKey: radius]),
              let output = filter.outputImage?.cropped(to: input.extent),
              let result = blurContext.createCGImage(output, from: input.extent) else { return nil }
        return result
    }
}

/// The card's page area and what stands in for its page. A press there is never a window drag, as in Arc,
/// where a card with no tab ("Search or Enter URL…") moves nothing and the window moves from the sidebar
/// and the bar (bug-800). A plain view says it may move the window, and the window is movable by its
/// background (bug-547), so the empty card dragged the window.
final class PagePlace: NSView {
    /// A click where there is no page yet.
    var onClick: (() -> Void)?
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) { if onClick == nil { super.mouseDown(with: event) } }
    override func mouseUp(with event: NSEvent) {
        guard let onClick else { return super.mouseUp(with: event) }
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick() }
    }
}

/// A stroke along its bounds' rounded edge (the layer's border), drawn over the card's other
/// views. One static layer: a focus change recolours or hides it, nothing redraws per frame.
final class FocusRingView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.borderWidth = 2
        layer?.cornerCurve = .continuous
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Clicks go to the bar and the page under it.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Arc's card shadow, fitted to its captures (Arc 1.171, light space, 2x, bug-178): a
/// Gaussian edge of 26 % black, 3.6 pt sigma, 0.8 pt low. Core Graphics' blur came out softer and
/// lighter than its nominal sigma (fitted on Pesto's own capture), hence 31 % and a 6.5 pt blur. Drawn as a
/// stretchable image, made once per corner radius and scale, so it costs nothing per frame and
/// stretches with the card while its frame animates. The card's own area is cut out: a card
/// whose page has not painted yet shows the window behind it, not the shadow.
final class CardShadowView: NSView {
    /// A blurred edge round the card: grey `white` at `alpha` under a Core Graphics `blur`, `drop` low, reaching `pad`.
    struct Look: Hashable {
        var white: CGFloat, alpha: CGFloat, blur: CGFloat, drop: CGFloat, pad: CGFloat

        /// Arc's card shadow.
        static let card = Look(white: 0, alpha: 0.31, blur: 6.5, drop: 0.8, pad: ceil(3 * 3.6 + 0.8))
    }

    /// How far the card shadow reaches past the card.
    static let pad: CGFloat = Look.card.pad
    let look: Look
    var cornerRadius: CGFloat = 0 { didSet { if cornerRadius != oldValue { refresh() } } }

    init(look: Look = .card) {
        self.look = look
        super.init(frame: .zero)
        wantsLayer = true
        layer?.contentsGravity = .resize
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); refresh() }

    private func refresh() {
        let scale = window?.backingScaleFactor ?? 2
        guard let image = Self.image(look, radius: cornerRadius, scale: scale) else { layer?.contents = nil; return }
        layer?.contents = image
        layer?.contentsScale = scale
        // The middle stretches: one point between the corners on each axis.
        let side = CGFloat(image.width) / scale, mid = look.pad + cornerRadius
        layer?.contentsCenter = CGRect(x: mid / side, y: mid / side, width: 1 / side, height: 1 / side)
    }

    private static var cache: [String: CGImage] = [:]

    private static func image(_ look: Look, radius: CGFloat, scale: CGFloat) -> CGImage? {
        let key = "\(look)/\(radius)@\(scale)"
        let pad = look.pad
        if let hit = cache[key] { return hit }
        // The card is the middle (2·radius + 1 pt square), the shadow pad around it.
        let card = 2 * radius + 1, side = card + 2 * pad
        let px = Int(ceil(side * scale))
        guard let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        let rect = CGRect(x: pad, y: pad, width: card, height: card)
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        // The blurred rect: Core Graphics' shadow of a shape drawn far off the canvas, so only its
        // shadow lands.
        let far: CGFloat = 10_000
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: far * scale, height: -look.drop * scale), blur: look.blur * scale,
                      color: NSColor(white: look.white, alpha: look.alpha).cgColor)
        ctx.translateBy(x: -far, y: 0)
        ctx.addPath(path)
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fillPath()
        ctx.restoreGState()
        // Cut the card out.
        ctx.setBlendMode(.clear)
        ctx.addPath(path)
        ctx.fillPath()
        let image = ctx.makeImage()
        cache[key] = image
        return image
    }
}
