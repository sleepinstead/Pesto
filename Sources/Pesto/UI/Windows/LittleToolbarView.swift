import AppKit
import PestoEngine
import SwiftUI

/// The strip's controls, drawn by AppKit as the toolbar's are: the address, a field only while the pointer is on
/// it, with the extensions and copy-link icons at its end, and the grey "Open in <Space> ⌘O | ⌄" button. Hover comes from
/// the shell's tracking (`state.hover`); clicks land here. They work on the first click even
/// when the page window holds key status, and only the empty parts of the strip drag the
/// window (a press on the pill or the button must not start a window-move session).
@MainActor
final class LittleToolbarView: NSView {
    private let state: LittleWindowState
    private let actions: LittleWindowActions
    private let store: SidebarStore
    private let line = CALayer()
    private let pill = NSView()
    /// The magnifier, or the open padlock for a page that isn't served over https (bug-330).
    private let search = NSImageView()
    private var isInsecure = false
    /// The open padlock before the address, when the profile indicator holds the left slot (bug-1157).
    private let labelPadlock = NSImageView()
    private var showsProfile = false

    /// The colours the strip is drawn in.
    private var tones: LittleChromeTones?
    /// Told the strip's colours, for the window behind the page's rim and its traffic lights; at once when set.
    var onStrip: ((LittleChromeTones) -> Void)? { didSet { if let tones { onStrip?(tones) } } }
    private let urlLabel = NSTextField.sidebarLabel(size: 13, weight: .medium)
    private let puzzle = LittleIconView(symbol: "puzzlepiece.extension", size: 15, weight: ToolbarComposition.littleWindowGlyphWeight)
    private let link = LittleIconView(symbol: "link", size: 14, weight: ToolbarComposition.littleWindowGlyphWeight)
    private let profileChip = LittleProfileChip()
    /// Back, left of the pill while the page has one behind (`LittleNavButtons`): an 11 pt chevron, 6 × 9.75 pt of ink
    /// as Arc's 6 × 9.5.
    private let back = LittleIconView(symbol: "chevron.left", size: 11, weight: ToolbarComposition.littleWindowGlyphWeight)
    private let openButton = NSView()
    private let openPart = NSView()
    private let openLabel = NSTextField.sidebarLabel(size: ButtonSize.medium.font, weight: .semibold)
    private let badge = NSView()
    private let badgeLabel = NSTextField.sidebarLabel(size: 10.5, weight: .semibold)
    private let divider = NSView()
    private let chevronPart = NSView()
    private let chevron = NSImageView()
    /// What the two menus hang from.
    var openAnchor: NSView { openButton }
    var puzzleAnchor: NSView { puzzle }
    /// Asked by the shell: does a press here hit a control (else it moves the window)?
    var isOverControl: ((NSPoint) -> Bool)?

    init(state: LittleWindowState, actions: LittleWindowActions, store: SidebarStore) {
        self.state = state
        self.actions = actions
        self.store = store
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(line)
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 8
        pill.layer?.cornerCurve = .continuous
        addSubview(pill)
        addSubview(back)
        search.wantsLayer = true
        search.layer?.cornerRadius = 5
        search.layer?.cornerCurve = .continuous
        search.imageScaling = .scaleNone
        showSecurity(insecure: false)
        pill.addSubview(search)
        pill.addSubview(urlLabel)
        labelPadlock.imageScaling = .scaleNone
        labelPadlock.isHidden = true
        pill.addSubview(labelPadlock)
        pill.addSubview(puzzle)
        pill.addSubview(link)
        pill.addSubview(profileChip)
        openButton.wantsLayer = true
        openButton.layer?.cornerRadius = ButtonSize.medium.corner
        openButton.layer?.cornerCurve = .continuous
        openButton.layer?.masksToBounds = true
        addSubview(openButton)
        openPart.wantsLayer = true
        openButton.addSubview(openPart)
        openPart.addSubview(openLabel)
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 5
        badge.layer?.cornerCurve = .continuous
        badgeLabel.stringValue = "⌘O"
        badge.addSubview(badgeLabel)
        openPart.addSubview(badge)
        divider.wantsLayer = true
        openButton.addSubview(divider)
        chevronPart.wantsLayer = true
        chevron.imageScaling = .scaleNone
        chevronPart.addSubview(chevron)
        openButton.addSubview(chevronPart)
        observe()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func observe() {
        let (url, hover, popupOpen, space, spaces, profile, waiting, extensions, extensionsOpen, pageBehind) = withObservationTracking {
            (state.url, state.hover, state.popupOpen, store.space(state.targetSpaceID) ?? store.focusedSpace, store.spaceOrder.count,
             // Arc's shouldShowProfileIndicators: only once there is a profile besides Default.
             store.profiles.isEmpty ? nil : store.profileName(state.profileID), state.awaitsFirstResponse,
             state.extensionCount, state.extensionsOpen, state.canGoBack)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        let tones = tones ?? state.tones
        if self.tones == nil { paint(tones) }
        let chevronShown = LittleMoveMenu.showsChevron(spaces: spaces)
        if state.showsChevron != chevronShown { state.showsChevron = chevronShown }
        divider.isHidden = !chevronShown
        chevronPart.isHidden = !chevronShown
        // Arc shows the host alone; a page without one (an internal page, a file) keeps its address.
        urlLabel.stringValue = url.isEmpty ? "" : LittleAddress.host(of: url) ?? SuggestionEngine.humanURL(url)
        showsProfile = profile != nil
        // Arc keeps the magnifier while a first response is awaited.
        showSecurity(insecure: !waiting && LittleAddress.isInsecure(url))
        pill.toolTip = url
        pill.layer?.backgroundColor = hover == .pill ? NSColor(tones.addressHover).cgColor : nil
        puzzle.hovered = hover == .puzzle || extensionsOpen
        puzzle.isHidden = !LittleExtensionsMenu.showsButton(extensions: extensions)
        link.hovered = hover == .link
        let showsBack = LittleNavButtons.showsBack(canGoBack: pageBehind)
        if back.isHidden == showsBack {
            back.isHidden = !showsBack
            needsLayout = true
        }
        back.hovered = hover == .back && showsBack
        profileChip.isHidden = profile == nil
        profileChip.name = profile ?? ""
        profileChip.hovered = hover == .profile
        openLabel.stringValue = "Open in " + SpaceMenuTitle.named(space.title, prefix: "Open in ").displayedName
        openButton.toolTip = "Open this page in \(space.title) as a tab (⌘O)"
        openPart.layer?.backgroundColor = NSColor(hover == .open ? tones.buttonHover : tones.button).cgColor
        chevronPart.layer?.backgroundColor = NSColor(hover == .chevron || popupOpen ? tones.buttonHover : tones.button).cgColor
        chevron.image = SidebarSymbols.image(popupOpen ? "chevron.up" : "chevron.down", size: 10, weight: .bold)
        needsLayout = true
    }

    private func paint(_ tones: LittleChromeTones) {
        self.tones = tones
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = NSColor(tones.strip).cgColor
        line.backgroundColor = NSColor(tones.line).cgColor
        badge.layer?.backgroundColor = NSColor(tones.key).cgColor
        divider.layer?.backgroundColor = NSColor(tones.buttonLine).cgColor
        CATransaction.commit()
        urlLabel.textColor = NSColor(tones.text)
        badgeLabel.textColor = NSColor(tones.keyText)
        openLabel.textColor = NSColor(tones.buttonText)
        chevron.contentTintColor = NSColor(tones.buttonText)
        showSecurity(insecure: isInsecure)
        puzzle.tones = tones
        link.tones = tones
        back.tones = tones
        profileChip.tones = tones
        onStrip?(tones)
    }

    /// A page that isn't served over https gets an open padlock before its address, orange on a pale orange tile
    /// (bug-330); a window without a page yet a magnifier.
    /// With the profile indicator in that slot (Arc's URLField.Accessory, bug-1157), neither shows there: the padlock
    /// goes before the address instead (URLField.shouldShowInsecureIconInLabel).
    private func showSecurity(insecure: Bool) {
        isInsecure = insecure
        let padlock = NSColor((tones ?? state.tones).padlock)
        let accessory = LittleAddressAccessory.pick(showsProfile: showsProfile, insecure: insecure)
        search.isHidden = accessory == .profileIndicator || accessory == .search && !urlLabel.stringValue.isEmpty
        search.layer?.backgroundColor = insecure ? padlock.withAlphaComponent(0.10).cgColor : nil
        search.image = SidebarSymbols.addressImage(insecure ? "lock.open" : "magnifyingglass", size: 13)
        search.contentTintColor = insecure ? padlock : tones.map { NSColor($0.icon) }
        labelPadlock.isHidden = !LittleAddressAccessory.padlockInLabel(showsProfile: showsProfile, insecure: insecure)
        labelPadlock.image = SidebarSymbols.image("lock.open", size: 12, weight: .medium)
        labelPadlock.contentTintColor = padlock
        needsLayout = true
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        line.frame = CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
        CATransaction.commit()
        let w = bounds.width, ch = LittleMetrics.controlHeight, y: CGFloat = 8
        // Open button: 10 + "Open in <space>" + 6 + ⌘O (4 + text + 4) + 7 | 1 | 29 (no ⌄ with one space).
        let tw = ceil(openLabel.attributedStringValue.size().width)
        let bw = ceil(badgeLabel.attributedStringValue.size().width) + 8
        let partW = 10 + tw + 6 + bw + 7
        let openW = partW + (state.showsChevron ? 1 + LittleMetrics.chevronWidth : 0)
        if state.openButtonWidth != openW { state.openButtonWidth = openW }
        openButton.frame = NSRect(x: w - LittleMetrics.rightMargin - openW, y: y, width: openW, height: ch)
        openPart.frame = NSRect(x: 0, y: 0, width: partW, height: ch)
        openLabel.frame = NSRect(x: 10 - SidebarText.inset, y: (ch - 16) / 2, width: tw + 2 * SidebarText.inset, height: 16)
        badge.frame = NSRect(x: 10 + tw + 6, y: (ch - 16) / 2, width: bw, height: 16)
        badgeLabel.frame = NSRect(x: 4 - SidebarText.inset, y: (16 - 14) / 2, width: bw - 8 + 2 * SidebarText.inset, height: 14)
        divider.frame = NSRect(x: partW, y: 0, width: 1, height: ch)
        chevronPart.frame = NSRect(x: partW + 1, y: 0, width: LittleMetrics.chevronWidth, height: ch)
        chevron.frame = chevronPart.bounds
        let navSize = LittleNavButtons.size
        back.frame = NSRect(x: LittleNavButtons.backLeft, y: y + (ch - navSize) / 2, width: navSize, height: navSize)
        // The pill fills the rest: from x 83, or after Back while it shows (Arc moves it the same way).
        let pillLeft = LittleNavButtons.pillLeft(showsBack: !back.isHidden)
        let pillW = max(0, openButton.frame.minX - LittleMetrics.pillGap - pillLeft)
        pill.frame = NSRect(x: pillLeft, y: y, width: pillW, height: ch)
        // The padlock's tile sits 4 pt in from the pill's left and top, 22 pt square.
        search.frame = isInsecure ? NSRect(x: 4, y: 4, width: 22, height: ch - 8) : NSRect(x: 0, y: 0, width: 34, height: ch)
        link.frame = NSRect(x: pillW - 2 - 26, y: 2, width: 26, height: 26)
        puzzle.frame = NSRect(x: pillW - 2 - 26 - 5 - 26, y: 2, width: 26, height: 26)
        let chipW = profileChip.isHidden ? 0 : profileChip.fittingWidth
        profileChip.frame = NSRect(x: LittleMetrics.profileChipLeading, y: (ch - LittleProfileChip.height) / 2,
                                   width: chipW, height: LittleProfileChip.height)
        if state.profileChipWidth != chipW { state.profileChipWidth = chipW }
        // Then the address, after what stands before it.
        var x: CGFloat = chipW > 0 ? LittleMetrics.profileChipLeading + chipW + 8 : search.isHidden ? 10 : 34
        if !labelPadlock.isHidden {
            labelPadlock.frame = NSRect(x: x, y: (ch - 14) / 2, width: 14, height: 14)
            x += 18
        }
        let end = (puzzle.isHidden ? link : puzzle).frame.minX - 8
        urlLabel.frame = NSRect(x: x - SidebarText.inset, y: (ch - 16) / 2, width: max(0, end - x) + 2 * SidebarText.inset, height: 16)
    }

    // MARK: Swipes

    private var swipe = LittleBarSwipe()

    /// Two fingers across the bar go back or forward, as over the page, where Chromium's history
    /// swipe takes them (bug-495). It needs System Settings' "Swipe between pages" on two fingers,
    /// as Chromium's does.
    override func scrollWheel(with event: NSEvent) {
        guard event.hasPreciseScrollingDeltas, NSEvent.isSwipeTrackingFromScrollEventsEnabled else {
            super.scrollWheel(with: event)
            return
        }
        switch event.phase {
        case .mayBegin, .began:
            swipe.begin()
            if event.phase == .began, swipe.move(dx: event.scrollingDeltaX, dy: event.scrollingDeltaY,
                                                 inverted: event.isDirectionInvertedFromDevice) { return }
        case .changed:
            if swipe.move(dx: event.scrollingDeltaX, dy: event.scrollingDeltaY, inverted: event.isDirectionInvertedFromDevice) { return }
        case .ended, .cancelled:
            if let direction = swipe.end(cancelled: event.phase == .cancelled) {
                actions.swipe(direction)
                return
            }
        default: break
        }
        super.scrollWheel(with: event)
    }

    // MARK: Clicks

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool {
        guard let window, let isOverControl else { return true }
        return !isOverControl(convert(window.mouseLocationOutsideOfEventStream, from: nil))
    }

    /// Presses on the empty strip move the window before they get here (mouseDownCanMoveWindow).
    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if !back.isHidden, back.frame.contains(p) {
            actions.goBack()
        } else if openButton.frame.contains(p) {
            if !chevronPart.isHidden, chevronPart.frame.contains(openButton.convert(p, from: self)) { actions.togglePopup() }
            else if !state.url.isEmpty { actions.promote(nil) }
        } else if pill.frame.contains(p) {
            let q = pill.convert(p, from: self)
            if link.frame.contains(q) { actions.copyURL() }
            else if !profileChip.isHidden, profileChip.frame.contains(q) { actions.showProfileMenu(profileChip) }
            else if !puzzle.isHidden, puzzle.frame.contains(q) { actions.toggleExtensions() }
            else { actions.openCommandBar() }
        }
    }
}

/// Arc's ProfileIndicatorView in the Little Arc's address field (URLField.Accessory.profileIndicator):
/// the profile smiley ("archie"), the profile's name and a chevron, as it opens the profile menu, on
/// the grey button's fill.
final class LittleProfileChip: NSView {
    static let height: CGFloat = 22
    private let face = ProfileAvatarView(frame: NSRect(x: 6, y: 4, width: 14, height: 14))
    private let label = NSTextField.sidebarLabel(size: 11, weight: .medium)
    private let chevron = NSImageView()
    private static let font = NSFont.systemFont(ofSize: 11, weight: .medium)
    var name = "" { didSet { if name != oldValue { label.stringValue = name; needsLayout = true } } }
    var hovered = false { didSet { paint() } }
    var tones: LittleChromeTones? { didSet { paint() } }

    private func paint() {
        guard let tones else { return }
        layer?.backgroundColor = NSColor(hovered ? tones.chipHover : tones.chip).cgColor
        let ink = NSColor(tones.text)
        label.textColor = ink
        face.ink = ink
        chevron.contentTintColor = ink
    }

    var fittingWidth: CGFloat {
        let textW = ceil((name as NSString).size(withAttributes: [.font: Self.font]).width)
        return 6 + 14 + 3 + textW + 4 + 8 + 6
    }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 60, height: Self.height))
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        label.font = Self.font
        label.lineBreakMode = .byClipping
        chevron.image = SidebarSymbols.image("chevron.down", size: 8, weight: .bold)
        chevron.imageScaling = .scaleNone
        addSubview(face)
        addSubview(label)
        addSubview(chevron)
        hovered = false
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        let textW = ceil((name as NSString).size(withAttributes: [.font: Self.font]).width)
        let th = ceil(label.intrinsicContentSize.height)
        label.frame = NSRect(x: 6 + 14 + 3 - SidebarText.inset, y: (Self.height - th) / 2, width: textW + 2 * SidebarText.inset, height: th)
        chevron.frame = NSRect(x: 6 + 14 + 3 + textW + 4, y: 0, width: 8, height: Self.height)
    }
}

/// Icon in the pill: 26pt hover square, brighter glyph.
private final class LittleIconView: NSView {
    private let glyph = NSImageView()
    /// The weight its glyph is drawn in.
    let weight: ToolbarComposition.GlyphWeight
    var hovered = false { didSet { paint() } }
    var tones: LittleChromeTones? { didSet { paint() } }
    private func paint() {
        guard let tones else { return }
        glyph.contentTintColor = NSColor(hovered ? tones.text : tones.icon)
        layer?.backgroundColor = hovered ? NSColor(tones.iconHover).cgColor : nil
    }

    init(symbol: String, size: CGFloat, weight: ToolbarComposition.GlyphWeight) {
        self.weight = weight
        super.init(frame: NSRect(x: 0, y: 0, width: 26, height: 26))
        wantsLayer = true
        layer?.cornerRadius = ButtonSize.medium.corner
        layer?.cornerCurve = .continuous
        glyph.image = SidebarSymbols.image(symbol, size: size, weight: weight.nsWeight)
        glyph.imageScaling = .scaleNone
        glyph.frame = bounds
        glyph.autoresizingMask = [.width, .height]
        addSubview(glyph)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
