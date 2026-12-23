import AppKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// Transient sidebar UI state shared between AppKit and SwiftUI.
@MainActor
@Observable
final class SidebarUIState {
    /// The browser window this sidebar belongs to (its space and open tab, see WindowSession).
    @ObservationIgnored var windowID = UUID()

    /// The tab whose tooltip carries "Double-click to rename" in this window (Arc's renameHintItemID, bug-944).
    @ObservationIgnored var renameHintItemID: UUID?

    /// The window is incognito: its downloads tray and Library list only its own downloads (bug-899).
    @ObservationIgnored var isIncognito = false

    /// The tab whose last click in the sidebar went back to its pinned page from its favicon: the
    /// second press of that double-click does nothing (bug-345). Kept per window: held on the row
    /// view, it was gone by the second press of a real double-click.
    @ObservationIgnored var iconWentBack: UUID?

    var renamingID: UUID?

    /// The ⌘T bar is open for a new tab: the focused space's New Tab row is the active row,
    /// filled like the selected tab, which loses its fill (Arc: isCommandBarNewTabPlaceholderActive).
    var newTabPlaceholderActive = false

    var draggingID: UUID?

    /// The tab that was open before the press that switched to the row being dragged: Arc shows it
    /// again while the drag over the page offers a split, and splits the dragged tab with it.
    var tabBeforePress: UUID?

    /// Loading progress per tab (0...1), fed by the browser manager.
    var progress: [UUID: Double] = [:]

    var loadedTabIDs: Set<UUID> = []

    /// Tabs with a live page in some window: loaded and not discarded by tab sleeping ("Fade pinned tabs that aren’t
    /// loaded", UnloadedTabFade).
    var awakeTabIDs: Set<UUID> = []

    /// Tabs using the camera or microphone (Arc's recording indicator).
    var capturingTabIDs: Set<UUID> = []

    /// The tabs calls share (Arc's yellow ring, TabSharing), and the ones a call can switch to instead.
    var sharedTabIDs: Set<UUID> = []

    var shareInsteadTabIDs: Set<UUID> = []


    /// Recently audible tabs, held for 2 s after sound stops so the speaker stays steady.
    var audibleTabIDs: Set<UUID> = []

    /// Immediate sound state for favorite music notes.
    var soundPlayingTabIDs: Set<UUID> = []

    /// The window's sidebar player (NowPlayingTrayView), fed by its BrowserManager.
    @ObservationIgnored let nowPlaying = NowPlaying()

    var canGoBack = false

    var canGoForward = false

    var isLoading = false

    /// The Peek on screen over this window, if any: with the address in the sidebar the field and its
    /// ← → ↻ stand for it (PeekAddress, bug-648).
    var peekPage: PeekAddress.Page?

    /// The window is in macOS fullscreen (no traffic lights), not a page's element fullscreen.
    var windowFullscreen = false

    /// Pesto is the frontmost app (Arc darkens the sidebar header's glyphs then).
    var appActive = true

    /// The window draws its active look (ShellView.windowActive, SidebarBackdrop.windowActive): an opaque theme's
    /// gradient shifts while it is false, as Arc's does (bug-1401).
    var windowActive = true

    /// Page theme colour of the visible tab ("#RRGGBB" or "").
    var pageThemeColor = ""

    /// Settings ▸ Tabs ▸ "Sidebar follows the page" (PageTint): each paged space's front page's toolbar colour, by
    /// space, so a swipe blends page to page (bug-1850); empty with the switch off. MainWindowController.syncPageTint sets it.
    var pageTints: [UUID: String] = [:]

    /// The theme this window's sidebar shows for a space: its front page's colour while the sidebar follows the page,
    /// for the space it is on and those a swipe pages to (bug-1850), else the space's own. Editors read `space.theme`.
    func shownTheme(of space: Space) -> SpaceTheme {
        guard let color = pageTints[space.id] else { return space.theme }
        return PageTint.theme(space: space.theme, pageColor: color, enabled: true)
    }

    /// shownTheme(of:)'s palette. Under "Translucent sidebar" a page's colour is opaque at the top, across the
    /// toolbar's band, and fades into the glass's opacity below (PageTint.glassFade), so the band reads as one.
    /// A page's colour keeps its own light or dark under View ▸ Appearance's Light or Dark, as the toolbar does.
    func shownPalette(of space: Space) -> SpacePalette {
        let tinted = pageTints[space.id] != nil
        var palette = shownTheme(of: space).palette(
            forcedDark: PageTint.forcedDark(SystemAppearance.shared.forcedDark, tinted: tinted),
            arcGround: PageTint.arcGround(tinted: tinted))
        guard palette.glass, tinted else { return palette }
        palette.glassFade = palette.gradientAlpha
        palette.gradientAlpha = 1
        palette.gradientAlphaBottom = 1
        return palette
    }

    /// The search buttons (sidebar, toolbar), which the search panel hangs from.
    @ObservationIgnored let searchAnchors = PanelAnchors()
    /// The Downloads buttons (sidebar's foot, toolbar, a split's strip): a download flies to the one on screen, and its panel
    /// hangs from it.
    @ObservationIgnored let downloadsAnchors = PanelAnchors()
    @ObservationIgnored let extensionsAnchors = PanelAnchors()
    var searchAnchor: NSView? { searchAnchors.shown }
    var downloadsAnchor: NSView? { downloadsAnchors.shown }
    var extensionsAnchor: NSView? { extensionsAnchors.shown }

    /// The pointer is over this window's sidebar, Library pages included (SidebarView's tracking area): the line above
    /// Today shows ↓ Clear then, as in Arc (TodayClear.buttonShown). Not observed, so the lists don't rebuild on every
    /// pass of the pointer; SpaceListView.sidebarHoverChanged tells their lines.
    @ObservationIgnored var pointerInSidebar = false

    /// The window shows its page alone (PestoCore FocusMode). Not saved.
    var focusMode = false

    /// Whether the window's sidebar is docked: its own choice, unless it is in Focus Mode.
    func showsSidebar(in store: SidebarStore) -> Bool {
        FocusMode.showsSidebar(chosen: store.window(windowID).sidebarVisible, focused: focusMode)
    }

    /// Tab chosen from the keyboard in another space (the tab switcher); Arc draws its
    /// yellow/black dashed ring around it until the mouse picks another tab.
    var keyboardFocusID: UUID?

    /// ⌃Space with the address in the sidebar (SidebarKeyRing, bug-1387): the row Arc's solid ring stands on while the
    /// sidebar's field has the keys; nil while it doesn't.
    var keyRing: SidebarKeyRing.Stop?

    @ObservationIgnored var onPointerOverDraggableChange: (Bool) -> Void = { _ in }

    /// Moving between rows, the next row's hover can arrive before the last
    /// one's exit; a shared flag then ended up false over a row and the press
    /// dragged the window instead of the tab. Each row clears only itself.
    @ObservationIgnored private var draggableUnderPointer: UUID? {
        didSet { if (oldValue != nil) != (draggableUnderPointer != nil) { onPointerOverDraggableChange(pointerOverDraggable) } }
    }

    /// Per-tab navigation state for split panes (each pane has its own toolbar).
    var navStates: [UUID: TabNavState] = [:]

    /// Panes currently shown in the window (empty when a single page shows).
    var splitPaneIDs: [UUID] = []

    /// Live space swipe, in pages away from the focused space (+ toward the next one);
    /// 0 at rest. The sidebar pages and the window tint follow it (Dia: PageSwipeController).
    @ObservationIgnored var spaceSwipeTracking = false
    var spaceSwipe: CGFloat = 0 { didSet { for f in spaceSwipeObservers { f() } } }

    /// The space pager and the window tint follow the swipe directly in AppKit, not through SwiftUI.
    @ObservationIgnored private var spaceSwipeObservers: [() -> Void] = []

    /// How far the tab list is overscrolled past the last space, in points; 0 when it isn't.
    /// Arc's "+" comes in with it (NewSpaceSwipe).
    var newSpacePull: CGFloat = 0 { didSet { if newSpacePull != oldValue { for f in newSpacePullObservers { f() } } } }

    @ObservationIgnored private var newSpacePullObservers: [() -> Void] = []

    /// Release velocity for the settle spring, relative to the distance left to travel.
    var spaceSettleVelocity: Double = 0

    /// The strip is springing onto its page (after a swipe or a space change); it takes no
    /// clicks or hovers until then.
    var spaceSettling = false

    @ObservationIgnored private var settleGeneration = 0

    /// Tabs picked with ⌘/⇧-click; closing acts on all of them.
    var multiSelection: Set<UUID> = []

    /// The tabs with a Peek, open or waiting on them (bug-242), and the peeked page's favicon, which
    /// their rows show.
    var peekBadges: [UUID: PeekBadge] = [:]

    /// Where the next ⇧-click range starts.
    var selectionAnchor: UUID?

    /// The open tab at the last ⌘/⇧-click pick: another tab opened since ends the picks (PicksAfterOpen, bug-1931).
    var openWhenPicked: UUID?

    /// A sidebar drag over the space's list and what releasing it would do.
    var listDrop: SidebarListDrop?
}

extension SidebarUIState {
    /// The pointer is over a draggable sidebar row or tile. The window is
    /// movable by its background; the window controller turns that off while
    /// this is true so a press starts SwiftUI's `.draggable`, not a window drag.
    var pointerOverDraggable: Bool { draggableUnderPointer != nil }

    func observeSpaceSwipe(_ f: @escaping () -> Void) { spaceSwipeObservers.append(f) }

    func observeNewSpacePull(_ f: @escaping () -> Void) { newSpacePullObservers.append(f) }

    /// Returns the settle's number for `endSpaceSettle`.
    func beginSpaceSettle() -> Int {
        spaceSettling = true
        settleGeneration &+= 1
        let generation = settleGeneration
        // A spring cut short may never report back: don't leave the strip ignoring clicks.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.endSpaceSettle(generation) }
        return generation
    }

    /// An earlier settle ending late leaves a newer one alone.
    func endSpaceSettle(_ generation: Int) {
        guard generation == settleGeneration, spaceSettling else { return }
        spaceSettling = false
        HitchMonitor.mark("swipe-settled")
    }

    struct PeekBadge: Equatable {
        let iconKey: String?
    }

    func navState(for id: UUID) -> TabNavState { navStates[id] ?? TabNavState() }

    /// ⌘-click toggles a tab or folder, ⇧-click adds the run of rows from the anchor (SidebarRowPicks, bug-1972).
    func pick(_ id: UUID, range: Bool, in store: SidebarStore) {
        let rows = store.pickableRows(in: store.focusedSpaceID(window: windowID), window: windowID)
        let open = store.selectedTabID(window: windowID)
        let picked = SidebarRowPicks.click(id, range: range, rows: rows, state: .init(picks: multiSelection, anchor: selectionAnchor), open: open)
        openWhenPicked = open
        if picked.picks != multiSelection { multiSelection = picked.picks }
        selectionAnchor = picked.anchor
    }

    /// The rows an action on this row moves: every picked tab and folder, in sidebar order, a row inside a picked folder
    /// going with its folder (SidebarRowPicks.acted), when the row is one of several picks; otherwise just the row.
    /// The row's own space, since a drag can switch spaces on the way to its drop.
    func group(for id: UUID, in store: SidebarStore) -> [UUID] {
        guard multiSelection.count > 1, multiSelection.contains(id) else { return [id] }
        let space = store.spaceID(ofItem: id) ?? store.focusedSpaceID(window: windowID)
        let order = store.pickableRows(in: space, window: windowID).map(\.id)
        return SidebarRowPicks.acted(multiSelection, order: order, folders: store.folderChain(of:))
    }

    /// `open` is now the open tab: the picks end when it is another tab than at the last pick, not one of them (bug-1931).
    func endPicks(ifAnotherTabOpened open: UUID?) {
        guard !PicksAfterOpen.stay(picks: multiSelection, open: open, openWhenPicked: openWhenPicked) else { return }
        clearPicks(anchor: open)
    }

    func clearPicks(anchor: UUID? = nil) {
        if !multiSelection.isEmpty { multiSelection = [] }
        selectionAnchor = anchor
    }
}

/// The buttons that open one panel: the panel hangs from the first on screen.
@MainActor
final class PanelAnchors {
    private let views = NSHashTable<NSView>.weakObjects()
    func add(_ view: NSView) { views.add(view) }
    /// The button being pressed; from the keyboard, the one on screen furthest to the right.
    var shown: NSView? {
        let press = NSApp?.currentEvent.flatMap { [.leftMouseDown, .leftMouseUp].contains($0.type) ? $0 : nil }
        let seen = views.allObjects.filter { v in
            guard let w = v.window, w.isVisible, !v.isHiddenOrHasHiddenAncestor, v.bounds.width > 0 else { return false }
            // A hidden sidebar and a floating toolbar put away wait outside the window.
            return w.contentView.map { $0.bounds.intersects(v.convert(v.bounds, to: $0)) } ?? false
        }
        return seen.first { v in press.map { v.window === $0.window && v.bounds.contains(v.convert($0.locationInWindow, from: nil)) } ?? false }
            ?? seen.max { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
    }
}

struct TabNavState: Equatable {
    var canGoBack = false
    var canGoForward = false
    var isLoading = false
    var themeColor = ""
    /// The service a WebKit page plays ("Spotify"), nil for Chromium's:
    /// its extension buttons dim and the Site Control Center says why.
    /// Pop-ups Chromium blocked on the page and not opened yet (bug-357): the blocked pop-ups button.
    var blockedPopups = 0
    /// Reader's button (bug-1202): the page has an article, or Reader is open over it.
    var reader = ToolbarComposition.ReaderButton.none
}

/// Things the sidebar needs AppKit to do.
@MainActor
final class SidebarActions {
    var openCommandBar: (CommandBarMode) -> Void = { _ in }
    /// The + row of a closed group's preview (Open folders on cards): ⌘T's bar, whose tab goes at the group's end.
    var newTabInGroup: (UUID) -> Void = { _ in }
    /// A click on the sidebar's address: Arc's panel hanging from it (bug-663).
    var openAddressPanel: (CommandBarMode) -> Void = { _ in }
    var closeTab: (UUID) -> Void = { _ in }
    /// Archive Tab in a Today tab's menu on Open folders on cards, which shows ⌘W's key: what ⌘W does, so the groups whose
    /// last tab it was go too (MainWindowController.closeTab).
    var closeTabAsCommandW: (UUID) -> Void = { _ in }
    /// Close Tab in a Favorite's right-click menu: it unloads, where ⌘W only deselects it (CloseSuccessor.pinnedClose).
    var closeTabFromItsMenu: (UUID) -> Void = { _ in }
    /// The row's ✕ on a tab it archives: the page is asked first, as for ⌘W (bug-944).
    var archiveTab: (UUID) -> Void = { _ in }
    var clearToday: (UUID) -> Void = { _ in }
    /// A group's ✕ or Close/Delete on cards (SidebarStore.deleteFolder, `closing` as there): each loaded page in it is
    /// asked first, as for ⌘W (bug-944), and Cancel on one keeps the group whole.
    var closeGroup: (UUID, Bool) -> Void = { _, _ in }
    /// A tab dragged out of every Pesto window and let go there (screen point): Arc opens it in a
    /// Blank Window where it was dropped (bug-219).
    var tearOffTab: (UUID, NSPoint) -> Void = { _, _ in }
    /// A Blank Window's "Move to…" picked a space (Arc: its tabs go there, the window closes).
    var moveBlankWindow: (UUID) -> Void = { _ in }
    var goBack: () -> Void = {}
    var goForward: () -> Void = {}
    /// Right-click (or hold) Back or Forward: the tab's history that way, hung under the button
    /// (bug-416). The tab is a split pane's, or nil for the one in front.
    var showBackForwardMenu: (UUID?, BackForwardMenu.Direction, NSView) -> Void = { _, _, _ in }
    var reload: () -> Void = {}
    /// Whether the focused page's site refreshes ignoring the cache, and picking it in Developer Mode's ⌄ menu (bug-942).
    var refreshIgnoresCache: () -> Bool = { false }
    var setRefreshIgnoresCache: (Bool) -> Void = { _ in }
    /// New Space… on the Library's Spaces page.
    var newSpace: () -> Void = {}
    /// Move to ▸ New Space…: the space is made with these tabs in it.
    var newSpaceWith: ([UUID]) -> Void = { _ in }
    /// Arc's space menu: the icon picker under the header, the rename dialog, the theme editor, a new
    /// profile for the space, the Library's Spaces page, and deleting this space (not the focused one).
    var changeSpaceIcon: (Space, NSView) -> Void = { _, _ in }
    var renameSpace: (Space) -> Void = { _ in }
    var newProfile: (UUID) -> Void = { _ in }
    var deleteSpace: (Space) -> Void = { _ in }
    var toggleSidebar: () -> Void = {}
    var restoreArchived: (UUID) -> Void = { _ in }
    var resetPinnedTab: (UUID) -> Void = { _ in }
    /// Close the Peeks a tab opened (a favorite going back to its pinned page, bug-1460).
    var dropPeeks: (UUID) -> Void = { _ in }
    /// Arc's "Share this tab instead" on a row (TabSharing): the call shares that tab, which shows.
    var shareTabInstead: (UUID) -> Void = { _ in }
    var separatePinnedTab: (UUID) -> Void = { _ in }
    var separateFavorite: (UUID) -> Void = { _ in }
    var editPinnedURL: (UUID) -> Void = { _ in }
    var openURL: (String) -> Void = { _ in }
    /// Pesto's one toast (PestoToast) in this window.
    var showToast: (ToastMessage) -> Void = { _ in }
    var performAction: (String) -> Void = { _ in }
    /// Double-click on an empty part of the header strip (sidebar title row or toolbar).
    var titleBarDoubleClick: () -> Void = {}
    /// Split view: make a pane the focused one (its toolbar acts on it).
    var focusPane: (UUID) -> Void = { _ in }
    /// Reader's button (bug-1202): Reader over that tab's page, or off again (nil: the selected tab).
    var toggleReader: (UUID?) -> Void = { _ in }
    /// Split view: close one pane (Arc: "Close this Split Pane").
    var closePane: (UUID) -> Void = { _ in }
    /// Split view: put a pane away in a corner thumbnail (SplitMinimize).
    var minimizePane: (UUID) -> Void = { _ in }
    /// Add ▸ Note: a new note beside the page that is open.
    var addNotePane: () -> Void = {}
    /// Split view: move a pane out into its own tab (Arc: "Separate Tab from Split").
    var separatePane: (UUID) -> Void = { _ in }
    /// Split view: put the panes in a layout from the pane's split menu, that pane the big one (Links ▸ "Stack panes in a split").
    var applySplitLayout: (SplitLayoutPreset, UUID) -> Void = { _, _ in }
    /// Split view: two panes trade places (the pane menu's Swap Panes, a pane dragged onto another; bug-1417).
    var swapPanes: (UUID, UUID) -> Void = { _, _ in }
    /// Split view: a pane dragged by its bar is at this screen point; it trades places with the pane there (bug-1417).
    var movePane: (UUID, NSPoint) -> Void = { _, _ in }
    /// Split view: pane-level navigation (goBack/goForward/reload by tab).
    var paneNavigate: (UUID, String) -> Void = { _, _ in }
    /// Split view: open the command bar for one pane (edit its URL / fill an empty pane).
    var editPaneURL: (UUID) -> Void = { _ in }
    /// Toolbar extension button (Chromium extension ID): run its action on the focused page.
    var runExtension: (String) -> Void = { _ in }
    /// Toolbar Extensions button: the extensions menu, under the pointer.
    var showExtensionsMenu: () -> Void = {}
    /// Site Settings in the toolbar's address: the Site Control Center for the pane, hung from the button's frame on screen.
    var showSiteSettings: (UUID?, NSRect?) -> Void = { _, _ in }
    /// The panels in MainWindowController+Panels: the puzzle piece's and the Downloads button's.
    var toggleExtensionsPanel: () -> Void = {}
    var toggleDownloadsPanel: () -> Void = {}
    /// The Add button that was pressed: its pop-up hangs from it.
    var toggleAddPanel: (NSView) -> Void = { _ in }
    /// The developer bar's puzzle piece: Arc's Extensions popover under it, for the pane (bug-944).
    var showDeveloperExtensions: (UUID?, NSRect?) -> Void = { _, _ in }
    /// The blocked pop-ups menu for a tab, hung from the button's frame on screen (bug-357).
    var showBlockedPopups: (UUID, NSRect?) -> Void = { _, _ in }
    /// A press on the sidebar's empty space, under its rows: it closes the Site Control Center, as Arc's does (bug-1514).
    var pressEmptySpace: () -> Void = {}
    /// Split view: a pane's pinned extension or Extensions button. The pane takes the focus
    /// first, so the action and the Site Control Center describe its page (bug-178).
    var paneRunExtension: (UUID, String) -> Void = { _, _ in }
    var paneExtensionsMenu: (UUID) -> Void = { _ in }
    /// The developer bar's address edited in place changed: the suggestions panel over the bar takes the text, its caret
    /// where it was (Arc, bug-1736).
    var editDeveloperAddress: (String, Int) -> Void = { _, _ in }
    /// The developer bar's address field: a typed URL or search, in the selected tab.
    var loadTyped: (String) -> Void = { _ in }
    /// The sidebar URL field edited in place (bug-344): Return with what was typed, in the selected
    /// tab or, for another host from a pinned tab, a new one (SidebarAddressEdit.commit).
    var commitAddress: (String) -> Void = { _ in }
    /// The toolbar's address edited in place: the same, for the tab its bar shows (a split pane's own).
    var commitTabAddress: (UUID, String) -> Void = { _, _ in }
    /// A typed URL or search in a new tab (⌘ + New Tab pastes the clipboard's text).
    var openTyped: (String) -> Void = { _ in }
}

extension EnvironmentValues {
}

extension UTType {
    static let pestoSidebarItem = UTType(exportedAs: "local.armaan.pestobrowser.sidebar-item")
}

struct SidebarDragItem: Codable, Transferable {
    let id: UUID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .pestoSidebarItem)
    }
}
