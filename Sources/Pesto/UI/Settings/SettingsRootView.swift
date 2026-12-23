import AppKit
import SwiftUI

/// The window's content: the sections, the header with ‹ ›, and the page.
@MainActor
final class SettingsRootView: SettingsLayerView {
    private let context: SettingsContext
    private let sidebar: SettingsSidebarView
    private let header: SettingsHeaderView
    private let area = SettingsLayerView()
    private let results: SettingsResultsView
    private var pages: [SettingsPage: SettingsFormView] = [:]
    private var current: NSView?
    private var shownStop: SettingsHistory.Stop?
    private var litCount = 0
    private let pageGate = ObservationGate()
    private let settingsGate = ObservationGate()
    private let sheets: NSHostingView<AnyView>

    private var nav: SettingsNavigation { context.nav }

    init(context: SettingsContext) {
        self.context = context
        sidebar = SettingsSidebarView(nav: context.nav)
        header = SettingsHeaderView(context: context)
        results = SettingsResultsView(context: context)
        sheets = NSHostingView(rootView: AnyView(SettingsSheets(nav: context.nav).environment(context.store).environment(context.bindings)))
        super.init(fill: SettingsPalette.window)
        area.layer?.masksToBounds = true
        [area, header, sidebar, sheets].forEach(addSubview)
        followPages()
        followSettings()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let side = SettingsMetrics.sidebarWidth, top = SettingsMetrics.headerHeight
        sidebar.frame = NSRect(x: 0, y: 0, width: side + 1, height: bounds.height)
        header.frame = NSRect(x: side + 1, y: 0, width: bounds.width - side - 1, height: top)
        area.frame = NSRect(x: side + 1, y: top, width: bounds.width - side - 1, height: bounds.height - top)
        current?.frame = area.bounds
        // Only what it presents shows.
        sheets.frame = NSRect(x: 0, y: 0, width: 1, height: 1)
    }

    private func followPages() {
        pageGate.track({
            let stop = nav.history.current, searching = nav.searching
            header.refresh()
            sidebar.selected = searching ? nil : stop.page.section
            if searching { results.refresh() }
            show(stop, searching: searching)
        }) { [weak self] in self?.followPages() }
    }

    private func followSettings() {
        settingsGate.track({
            _ = context.store.settings
            (current as? SettingsFormView)?.refresh(animated: true)
        }) { [weak self] in self?.followSettings() }
    }

    /// Everything as it is now, before the window comes up: what is written once a turn has passed would be seen changing.
    func settle() {
        followPages()
        followSettings()
        layoutSubtreeIfNeeded()
        (current as? SettingsFormView)?.scrollToTop()
    }

    private func form(_ page: SettingsPage) -> SettingsFormView {
        if let f = pages[page] { return f }
        let f = SettingsFormView(page: page, context: context)
        pages[page] = f
        return f
    }

    private func show(_ stop: SettingsHistory.Stop, searching: Bool) {
        let next: NSView = searching ? results : form(stop.page)
        if next !== current {
            let was = current, before = shownStop
            next.frame = area.bounds
            (next as? SettingsFormView)?.refresh(animated: false)
            if let form = next as? SettingsFormView, nav.highlight?.count == litCount, before?.page.parent != stop.page { form.scrollToTop() }
            area.addSubview(next)
            current = next
            was?.removeFromSuperview()
            // A page a row opened slides in from the right, and back out to it, a few points as it fades in.
            if let before, !searching, window?.isVisible == true, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let deeper = stop.page.parent != nil && before.page == stop.page.parent
                let back = before.page.parent != nil && before.page.parent == stop.page
                if deeper || back { slide(next, from: deeper ? 24 : -24) }
            }
        }
        if !searching { shownStop = stop }
        if let lit = nav.highlight, lit.count != litCount {
            litCount = lit.count
            (current as? SettingsFormView)?.light(lit.title)
        }
    }

    private func slide(_ view: NSView, from x: CGFloat) {
        view.wantsLayer = true
        let move = CABasicAnimation(keyPath: "transform.translation.x")
        move.fromValue = x
        move.toValue = 0
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        let both = CAAnimationGroup()
        both.animations = [move, fade]
        both.duration = 0.2
        both.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
        view.layer?.add(both, forKey: "slide")
    }

    func prewarm() {
        guard let page = SettingsPage.allCases.first(where: { page in
            pages[page] == nil && SettingsCatalog.sections(page).allSatisfy { $0.hosted == nil }
        }) else { return }
        let f = form(page)
        f.frame = NSRect(x: 0, y: 0, width: SettingsMetrics.windowSize.width - SettingsMetrics.sidebarWidth - 1,
                         height: SettingsMetrics.windowSize.height - SettingsMetrics.headerHeight)
        f.layoutSubtreeIfNeeded()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.prewarm() }
    }

    // MARK: Keys

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard flags == .command, window?.attachedSheet == nil else { return super.performKeyEquivalent(with: event) }
        switch event.charactersIgnoringModifiers {
        case "f": nav.startSearch()
        case "[": nav.back()
        case "]": nav.forward()
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }
    /// Esc gives a search up.
    override func cancelOperation(_ sender: Any?) { if nav.searching { nav.endSearch() } }
}

/// The lists Settings edits in a sheet. SwiftUI's own sheet, so each one's Done and Esc close it.
private struct SettingsSheets: View {
    @Bindable var nav: SettingsNavigation

    var body: some View {
        Color.clear
            .sheet(item: $nav.sheet) { sheet in
                switch sheet {
                case .quickActions: QuickActionsView()
                case .lightSites: KeepActiveSitesView(list: \.lightWebsiteList, copy: .keptLight)
                case .keepActiveSites: KeepActiveSitesView()
                case .airTraffic: AirTrafficControlView()
                case .linkHandlers: LinkHandlersView()
                case .installedApps: InstalledAppsView()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: LinkHandlersView.show)) { _ in nav.sheet = .linkHandlers }
    }
}

// MARK: - Sections

/// The sections down the left: 30 pt rows, the open one on Dia's blue.
@MainActor
final class SettingsSidebarView: SettingsLayerView {
    private let nav: SettingsNavigation
    private var rows: [Row] = []
    var selected: SettingsPage? { didSet { if selected != oldValue { rows.forEach { $0.isChosen = $0.page == selected } } } }

    init(nav: SettingsNavigation) {
        self.nav = nav
        super.init(fill: SettingsPalette.sidebar)
        for page in SettingsPage.sections {
            let row = Row(page: page) { nav.open(page) }
            rows.append(row)
            addSubview(row)
        }
        let line = SettingsLayerView(fill: SettingsPalette.sidebarEdge)
        line.autoresizingMask = [.height, .minXMargin]
        addSubview(line)
        line.frame = NSRect(x: -1, y: 0, width: 1, height: 0)
        setAccessibilityElement(true)
        setAccessibilityRole(.list)
        setAccessibilityLabel("Settings sections")
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        for (i, row) in rows.enumerated() { row.frame = NSRect(x: 10, y: 64 + CGFloat(i) * 30, width: 176, height: 30) }
        subviews.last?.frame = NSRect(x: bounds.width - 1, y: 0, width: 1, height: bounds.height)
    }

    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        guard event.keyCode == 125 || event.keyCode == 126, let now = SettingsPage.sections.firstIndex(of: nav.page.section) else { return super.keyDown(with: event) }
        let next = now + (event.keyCode == 125 ? 1 : -1)
        if SettingsPage.sections.indices.contains(next) { nav.open(SettingsPage.sections[next]) }
    }

    private final class Row: SettingsLayerView {
        let page: SettingsPage
        private let action: () -> Void
        private let icon = NSImageView()
        private let label = NSTextField(labelWithString: "")
        var isChosen = false { didSet { if isChosen != oldValue { recolor() } } }
        private var hovered = false { didSet { recolor() } }

        init(page: SettingsPage, action: @escaping () -> Void) {
            self.page = page
            self.action = action
            super.init(corner: 5)
            icon.image = SettingsSectionIcon.image(page)
            label.stringValue = page.title
            label.font = .systemFont(ofSize: 14)
            addSubview(icon)
            addSubview(label)
            recolor()
        }
        required init?(coder: NSCoder) { fatalError() }

        private func recolor() {
            fill = isChosen ? SettingsPalette.selection : hovered ? SettingsPalette.hoveredRow : nil
            icon.contentTintColor = isChosen ? .white : SettingsPalette.sectionIcon
            label.textColor = isChosen ? .white : SettingsPalette.sectionText
        }
        override func layout() {
            super.layout()
            icon.frame = NSRect(x: 9, y: 4, width: 22, height: 22)
            label.frame = NSRect(x: 38, y: 6, width: bounds.width - 44, height: 18)
        }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        }
        override func mouseEntered(with event: NSEvent) { hovered = true }
        override func mouseExited(with event: NSEvent) { hovered = false }
        override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
        // On the press, as a list does.
        override func mouseDown(with event: NSEvent) { action() }
        override var mouseDownCanMoveWindow: Bool { false }
        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .button }
        override func accessibilityLabel() -> String? { page.title }
        override func isAccessibilitySelected() -> Bool { isChosen }
        override func accessibilityPerformPress() -> Bool { action(); return true }
    }
}

// MARK: - Header

/// ‹ › and the page's name, with search at the right end.
@MainActor
final class SettingsHeaderView: SettingsLayerView, NSTextFieldDelegate {
    private let context: SettingsContext
    private var nav: SettingsNavigation { context.nav }
    private let title = NSTextField(labelWithString: "")
    private let back, forward, search: SettingsGlyphButton
    private let field = NSTextField()

    init(context: SettingsContext) {
        self.context = context
        let nav = context.nav
        back = SettingsGlyphButton("chevron.left", size: 14, label: "Back") { nav.back() }
        forward = SettingsGlyphButton("chevron.right", size: 14, label: "Forward") { nav.forward() }
        search = SettingsGlyphButton("magnifyingglass", size: 13, label: "Search Settings") { nav.searching ? nav.endSearch() : nav.startSearch() }
        search.toolTip = "Search Settings (⌘F)"
        super.init(fill: SettingsPalette.window)
        title.font = .systemFont(ofSize: 15, weight: .bold)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 15)
        field.placeholderString = "Search Settings"
        field.delegate = self
        field.isHidden = true
        [title, back, forward, search, field].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var mouseDownCanMoveWindow: Bool { true }

    override func layout() {
        super.layout()
        // Dia's: ‹ and › centred 18 and 43 pt into the page, the title from 66.
        back.frame = NSRect(x: 6, y: 14, width: 24, height: 24)
        forward.frame = NSRect(x: 31, y: 14, width: 24, height: 24)
        title.frame = NSRect(x: 64, y: 16, width: bounds.width - 120, height: 20)
        field.frame = NSRect(x: 64, y: 16, width: bounds.width - 120, height: 20)
        search.frame = NSRect(x: bounds.width - 20 - 26, y: 13, width: 26, height: 26)
    }

    func refresh() {
        let searching = nav.searching
        let name = nav.page == .profile ? context.store.profileName(nav.profile) : nav.page.title
        if title.stringValue != name { title.stringValue = name }
        title.isHidden = searching
        back.isEnabled = nav.history.canGoBack || searching
        forward.isEnabled = nav.history.canGoForward && !searching
        search.symbol = searching ? "xmark" : "magnifyingglass"
        guard field.isHidden == searching else { return }
        field.isHidden = !searching
        field.stringValue = nav.query
        if searching { window?.makeFirstResponder(field) } else if window?.firstResponder is NSText { window?.makeFirstResponder(nil) }
    }

    func controlTextDidChange(_ obj: Notification) { nav.query = field.stringValue }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(moveDown(_:)): nav.moveSelection(1)
        case #selector(moveUp(_:)): nav.moveSelection(-1)
        case #selector(cancelOperation(_:)): nav.endSearch()
        case #selector(insertNewline(_:)):
            let r = nav.results
            if r.indices.contains(nav.selection) { nav.reveal(r[nav.selection], in: context.store.settings) }
        default: return false
        }
        return true
    }
}

final class SettingsGlyphButton: SettingsPressView {
    var symbol: String { didSet { if symbol != oldValue { needsDisplay = true } } }
    private let size: CGFloat
    private let label: String
    private let action: () -> Void

    init(_ symbol: String, size: CGFloat, label: String, action: @escaping () -> Void) {
        self.symbol = symbol
        self.size = size
        self.label = label
        self.action = action
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        if hovered, isEnabled {
            SettingsPalette.button.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        }
        if symbol == "chevron.left" || symbol == "chevron.right" {
            // Dia's: taller and thinner than the symbol of the same width.
            let out: CGFloat = symbol == "chevron.left" ? -4.2 : 4.2
            let p = NSBezierPath()
            p.move(to: NSPoint(x: bounds.midX - out, y: bounds.midY - 7.5))
            p.line(to: NSPoint(x: bounds.midX + out, y: bounds.midY))
            p.line(to: NSPoint(x: bounds.midX - out, y: bounds.midY + 7.5))
            p.lineWidth = 1.5
            p.lineCapStyle = .round
            p.lineJoinStyle = .round
            NSColor.labelColor.withAlphaComponent(isEnabled ? 0.5 : 0.25).setStroke()
            return p.stroke()
        }
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: .medium).applying(.init(paletteColors: [.secondaryLabelColor]))
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config) else { return }
        image.draw(in: NSRect(x: bounds.midX - image.size.width / 2, y: bounds.midY - image.size.height / 2, width: image.size.width, height: image.size.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
    override var isEnabled: Bool { didSet { alphaValue = 1; needsDisplay = true } }
    override func press() { action() }
    override func mouseDown(with event: NSEvent) { if isEnabled { action() } }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { label }
}

// MARK: - Search results

/// What a search found, in the page's place: each setting's name with where it is.
@MainActor
final class SettingsResultsView: NSView {
    private let context: SettingsContext
    private var nav: SettingsNavigation { context.nav }
    private let scroll = NSScrollView()
    private let list = Flipped()
    private let hint = NSTextField(labelWithString: "")
    private var rows: [Row] = []
    private var found: [SettingsEntry] = []

    init(context: SettingsContext) {
        self.context = context
        super.init(frame: .zero)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.automaticallyAdjustsContentInsets = false
        scroll.documentView = list
        hint.font = .systemFont(ofSize: 13)
        hint.textColor = .secondaryLabelColor
        hint.alignment = .center
        addSubview(scroll)
        addSubview(hint)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    func refresh() {
        let now = nav.results, selection = nav.selection
        if now != found || (now.isEmpty && !rows.isEmpty) {
            found = now
            rows.forEach { $0.removeFromSuperview() }
            rows = now.map { entry in
                Row(entry) { [context] in context.nav.reveal(entry, in: context.store.settings) }
            }
            rows.forEach(list.addSubview)
            needsLayout = true
        }
        for (i, row) in rows.enumerated() { row.isChosen = i == selection }
        if rows.indices.contains(selection) {
            layoutSubtreeIfNeeded()
            rows[selection].scrollToVisible(rows[selection].bounds)
        }
        let typed = nav.query.trimmingCharacters(in: .whitespaces)
        hint.stringValue = typed.isEmpty ? "Find any setting by name or by what it does." : now.isEmpty ? "No settings match “\(typed)”." : ""
    }

    override func layout() {
        super.layout()
        scroll.frame = bounds
        for (i, row) in rows.enumerated() { row.frame = NSRect(x: SettingsMetrics.paneInset, y: 12 + CGFloat(i) * 46, width: SettingsMetrics.cardWidth, height: 44) }
        list.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(bounds.height, 24 + CGFloat(rows.count) * 46))
        hint.frame = NSRect(x: 0, y: bounds.height / 2 - 34, width: bounds.width, height: 18)
    }

    private final class Flipped: NSView { override var isFlipped: Bool { true } }

    private final class Row: SettingsLayerView {
        private let action: () -> Void
        private let icon = NSImageView()
        private let title: NSTextField
        private let trail: NSTextField
        var isChosen = false { didSet { fill = isChosen ? SettingsPalette.selectedRow : nil } }

        init(_ entry: SettingsEntry, action: @escaping () -> Void) {
            self.action = action
            title = NSTextField(labelWithString: entry.title)
            trail = NSTextField(labelWithString: entry.trail)
            super.init(corner: 8)
            icon.image = SettingsSectionIcon.image(entry.page)
            icon.contentTintColor = SettingsPalette.sectionIcon
            title.font = .systemFont(ofSize: 13)
            trail.font = .systemFont(ofSize: 11)
            trail.textColor = .secondaryLabelColor
            [icon, title, trail].forEach(addSubview)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layout() {
            super.layout()
            icon.frame = NSRect(x: 10, y: 11, width: 22, height: 22)
            title.frame = NSRect(x: 40, y: 6, width: bounds.width - 50, height: 16)
            trail.frame = NSRect(x: 40, y: 23, width: bounds.width - 50, height: 14)
        }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        }
        override func mouseEntered(with event: NSEvent) { if !isChosen { fill = SettingsPalette.hoveredRow } }
        override func mouseExited(with event: NSEvent) { if !isChosen { fill = nil } }
        override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
        override func mouseDown(with event: NSEvent) { action() }
        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .button }
        override func accessibilityLabel() -> String? { title.stringValue + ", " + trail.stringValue }
        override func accessibilityPerformPress() -> Bool { action(); return true }
    }
}
