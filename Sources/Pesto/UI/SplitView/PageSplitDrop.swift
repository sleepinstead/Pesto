import AppKit

/// A sidebar tab, or a page's link, dragged over a window's panes makes a split where it is let
/// go (SplitDropProposal decides where): Arc's drag-to-split for tabs, and Pesto's for links
/// (bug-419, Arc takes no link there). While the drag offers a split the window shows the
/// drop region and the drag image is Arc's dark card with the tab's icon and title.
@MainActor
final class PageSplitDrop: PageDropTarget {
    weak var owner: MainWindowController?

    enum Payload: Equatable {
        case tab(UUID)
        case link(SidebarLinkDrop.Tab)

        var isLink: Bool { if case .link = self { true } else { false } }
    }

    /// Where a drop goes now, and what the window shows of it: a drag that rushes past shows nothing yet (SplitDropIntent).
    private var current: SplitDropProposal.Target?
    private var shown: SplitDropProposal.Target?
    private var intent = SplitDropIntent()
    /// The drag is a link over a window with no page, which opens it in a new tab there (bug-1296).
    private var opensNewTab = false
    /// The dragged tab the press switched to, while the window shows the tab from before the
    /// press in its place (Arc does: the split is made with the page you were on).
    private var swapped: (dragged: UUID, shown: UUID)?
    private var exitPending = 0
    /// The drag image before Pesto's card replaced it, given back when the drag leaves.
    private var savedImages: [Int: [NSDraggingImageComponent]] = [:]
    private var savedFrames: [Int: NSRect] = [:]
    /// The drag whose images those are (NSDraggingInfo.draggingSequenceNumber).
    private var cardDrag: Int?

    init(owner: MainWindowController) { self.owner = owner }

    static func payload(on pb: NSPasteboard) -> Payload? {
        if let data = pb.data(forType: .pestoSidebarItem), let item = try? JSONDecoder().decode(SidebarDragItem.self, from: data) {
            return .tab(item.id)
        }
        return SpaceListView.link(on: pb).map(Payload.link)
    }

    // MARK: PageDropTarget

    func pageDragUpdated(_ info: NSDraggingInfo) -> NSDragOperation? {
        exitPending += 1
        guard let owner, let shell = owner.shell, let payload = Self.payload(on: info.draggingPasteboard) else { return clear(info) }
        let store = owner.store
        let point = shell.contentContainer.convert(info.draggingLocation, from: nil)
        let layout = shell.dropLayout
        if SplitDropProposal.opensLinkInNewTab(at: point, ids: layout.ids, area: layout.area, link: payload.isLink) {
            opensNewTab = true
            return .copy
        }
        opensNewTab = false
        // The press switched to the dragged tab: where the drag offers a split, Arc shows the
        // tab from before the press again and splits with it.
        var swapTo: (dragged: UUID, shown: UUID)?
        if case .tab(let id) = payload {
            guard store.item(id)?.isTab == true else { return clear(info) }
            if swapped == nil, shell.dropLayout.ids.contains(id) {
                guard let before = owner.sidebarUI.tabBeforePress, before != id, store.item(before)?.isTab == true,
                      !store.paneTabIDs(for: before).contains(id), shell.dropLayout.ids == [id] else { return clear(info) }
                swapTo = (id, before)
            }
        }
        guard let proposal = SplitDropProposal.propose(at: point, ids: layout.ids, frames: shell.dropBaseFrames, orientation: layout.orientation,
                                                       area: layout.area, region: layout.frames[ShellView.dropRegionID], current: shown,
                                                       sidebarSide: owner.sidebarDocked, sidebarOn: shell.sidebarSide, link: payload.isLink,
                                                       paneLimit: store.splitPaneLimit, stacking: Self.stacking(store: store, shell: shell),
                                                       lines: shell.shownStackLines) else { return clear(info) }
        if let swapTo {
            swapped = swapTo
            store.selectTab(swapTo.shown, window: owner.windowID)
            owner.refresh()
            // The panes changed under the drag; the next update proposes against them, unless
            // they are one page as before.
            guard owner.shell.dropLayout.ids.count == 1 else { showCard(info, for: payload); return .move }
        }
        current = proposal
        if intent.settles(at: point, time: CACurrentMediaTime()) { show(proposal) }
        showCard(info, for: payload)
        if case .tab = payload { return .move }
        return .copy
    }

    /// The drag left: the page under it may take it at once, and the shell's own view may take
    /// it in the same pass, so the region waits a turn of the run loop before it goes.
    func pageDragExited() {
        if current != nil { PestoLog.note("splitDrop: exited") }
        exitPending += 1
        let mark = exitPending
        DispatchQueue.main.async { [weak self] in
            guard let self, self.exitPending == mark else { return }
            _ = self.clear(nil)
        }
    }

    func pageDragPerform(_ info: NSDraggingInfo) -> Bool {
        PestoLog.note("splitDrop: perform \(current.map(Self.describe) ?? "nothing")")
        defer { savedImages = [:]; savedFrames = [:]; cardDrag = nil; opensNewTab = false }
        if opensNewTab, let owner, case .link(let link)? = Self.payload(on: info.draggingPasteboard) {
            Self.openInNewTab(link, store: owner.store, window: owner.windowID)
            owner.refresh()
            // From another app, the window comes forward with its new tab, as Arc's does (bug-1332).
            if !NSApp.isActive, LinkDropActivation.bringsPestoForward(.emptyWindow, pestoIsActive: false) {
                PestoLog.note("splitDrop: a link from another app on a window with no page brings Pesto forward")
                owner.showWindow(nil)
                if !HitchMonitor.background { NSApp.activate(ignoringOtherApps: true) }
            }
            return true
        }
        guard let owner, let target = current, let payload = Self.payload(on: info.draggingPasteboard) else { return false }
        let layout = owner.shell.dropLayout
        let orientation = owner.shell.splitOrientation
        swapped = nil
        (current, shown, intent) = (nil, nil, .init())
        owner.shell.dropReplaceID = nil
        // Its pane opens from the card under the pointer.
        let card = NSRect(origin: info.draggedImageLocation, size: Self.cardSize), look = Self.look(of: payload, owner: owner)
        owner.shell.landDrop(from: owner.shell.contentContainer.convert(card, from: nil), content: Self.card(title: look.title, icon: look.icon, filled: false))
        guard Self.drop(payload, at: target, panes: layout.ids, splitOrientation: orientation, store: owner.store, window: owner.windowID) != nil else { return false }
        owner.refresh()
        return true
    }

    // MARK: Dropping

    /// Links ▸ "Stack panes in a split" is on and the panes aren't a grid: a pane's top and bottom stack.
    static func stacking(store: SidebarStore, shell: ShellView) -> Bool {
        store.settings.splitStacks && !shell.showsGrid
    }

    /// Puts the tab or link in the window's split at `target` (a new split with the page shown
    /// when there is one page) and opens it; a replaced pane goes back to the sidebar, right after
    /// the split. Returns the new pane, nil when nothing changed.
    @discardableResult
    static func drop(_ payload: Payload, at target: SplitDropProposal.Target, panes: [UUID], splitOrientation: SplitOrientation,
                     store: SidebarStore, window: UUID?) -> UUID? {
        guard let anchor = panes.first else { return nil }
        let insert: SplitDropProposal.Insert
        var replaced: UUID?
        var stackWith: SplitDropProposal.Stack?
        // The split's stacks (Links ▸ "Stack panes in a split"), and the sizes a first stack starts from. They are kept
        // in step with the panes with the setting off too, so turning it on again shows each pane where it was.
        let before = store.splitContaining(anchor)?.split
        let shownStacks = before?.stacks.map { $0.pruned(to: panes) }.flatMap { $0.isStacked ? $0 : nil }
        switch target {
        case .insert(let i):
            guard panes.count < store.splitPaneLimit else { return nil }
            insert = i
        case .replace(let index):
            guard panes.indices.contains(index), panes.count > 1 else { return nil }
            insert = .init(index: index, orientation: splitOrientation)
            replaced = panes[index]
        case .stack(let s):
            guard panes.count < store.splitPaneLimit, panes.count > 1, panes.indices.contains(s.index) else { return nil }
            insert = .init(index: s.index + (s.after ? 1 : 0), orientation: splitOrientation)
            stackWith = s
        }
        let index = min(max(0, insert.index), panes.count)
        // The place among all the split's panes: `panes` are those on screen, without the minimized ones.
        let slot = SplitMinimize.childIndex(index, shown: panes, children: store.paneTabIDs(for: anchor))
        let pane: UUID
        switch payload {
        case .tab(let id):
            guard !panes.contains(id), store.item(id)?.isTab == true else { return nil }
            if let split = store.splitContaining(anchor) {
                // A full split takes the tab only in a pane's place (bug-419): it refused, and the pane the
                // tab had once opened (paneID's activeTabBeforeCreationID) was taken for the new one and
                // replaced, so the split lost a pane. Only a pane that wasn't there before is the drop's.
                let before = Set(split.children)
                store.addToSplit(split.id, tabID: id, at: slot, replacing: replaced)
                guard let s = store.splitContaining(anchor), let p = store.paneID(for: id, in: s), !before.contains(p) else { return nil }
                pane = p
            } else {
                var order = panes
                order.insert(id, at: index)
                guard let s = store.createSplit(with: order, at: anchor), let p = store.paneID(for: id, in: s) else { return nil }
                pane = p
            }
        case .link(let link):
            let ref = index < panes.count ? panes[index] : panes[panes.count - 1]
            guard let tab = store.addEmptyPane(nextTo: ref, placement: index >= panes.count ? .afterAnchor : .beforeAnchor, url: link.url, title: link.title, window: window) else { return nil }
            pane = tab.id
        }
        guard let split = store.splitContaining(pane) else { return nil }
        let others = (store.item(split.id)?.children ?? []).filter { $0 != pane }
        var factors = SplitPaneLayout.normalizedFactors(ids: others, stored: split.split?.widthFactors ?? [:])
        if let replaced {
            store.separateFromSplit(replaced)
            // The page takes the replaced pane's share.
            factors[pane] = factors.removeValue(forKey: replaced)
            store.setSplitWidthFactors(split.id, factors.mapValues(Double.init))
        } else {
            if split.split?.orientation != insert.orientation { store.flipSplitOrientation(split.id) }
            // The others keep their proportions and make room, as the region showed.
            let shares = SplitDropProposal.panes(others.map { SplitPaneLayout.Pane(id: $0, factor: factors[$0] ?? 0) }, inserting: pane, at: insert)
            store.setSplitWidthFactors(split.id, Dictionary(uniqueKeysWithValues: shares.map { ($0.id, Double($0.factor)) }))
        }
        if let s = stackWith {
            // In the pane's stack, which shares its place with it; a split without stacks gets one line per pane first.
            let base = shownStacks ?? SplitStacks.lines(of: panes, widthFactors: before?.widthFactors ?? [:])
            store.setSplitStacks(split.id, base.stacking(pane, with: panes[s.index], after: s.after))
        } else if let shownStacks {
            // A stacked split keeps its stacks: a replaced pane's place, or a line of its own beside the others.
            store.setSplitStacks(split.id, replaced.map { shownStacks.replacing($0, with: pane) }
                ?? shownStacks.insertingLine(pane, at: shownStacks.line(startingAt: insert.index)))
        }
        store.selectTab(pane, window: window)
        return pane
    }

    /// A link let go on a window with no page: a new tab in that window's space, open (Arc, bug-1296).
    @discardableResult
    static func openInNewTab(_ link: SidebarLinkDrop.Tab, store: SidebarStore, window: UUID?) -> SidebarItem {
        PestoLog.note("splitDrop: new tab for a link on a window with no page")
        return store.createTab(url: link.url, title: link.title, select: true, window: window, fresh: true)
    }

    /// The region for a new pane, or the ring on the pane a drop would replace.
    private func show(_ target: SplitDropProposal.Target) {
        guard target != shown, let shell = owner?.shell else { return }
        shown = target
        shell.setDropPreview(target, label: Self.label(target, store: owner?.store, shell: shell))
        if case .replace(let index) = target {
            let ids = shell.dropLayout.ids
            shell.dropReplaceID = ids.indices.contains(index) ? ids[index] : nil
        } else {
            shell.dropReplaceID = nil
        }
    }

    /// What the region says: where the page goes, with Links ▸ "Stack panes in a split" on; nothing, as in Arc, off.
    static func label(_ target: SplitDropProposal.Target, store: SidebarStore?, shell: ShellView) -> String? {
        guard store?.settings.splitStacks == true else { return nil }
        return SplitDropProposal.label(for: target, panes: shell.dropLayout.ids.count, orientation: shell.splitOrientation)
    }

    static func describe(_ t: SplitDropProposal.Target) -> String {
        switch t {
        case .insert(let i): "\(i.orientation.rawValue) \(i.index)"
        case .replace(let i): "replace \(i)"
        case .stack(let s): "stack \(s.after ? "after" : "before") \(s.index)"
        }
    }

    // MARK: Leaving

    /// Takes the region and the card away and shows the dragged tab again; nil, for the page.
    @discardableResult
    private func clear(_ info: NSDraggingInfo?) -> NSDragOperation? {
        opensNewTab = false
        guard let owner else { return nil }
        (current, intent) = (nil, .init())
        if shown != nil {
            shown = nil
            owner.shell.setDropPreview(nil)
            owner.shell.dropReplaceID = nil
        }
        if let s = swapped {
            swapped = nil
            if owner.store.item(s.dragged) != nil {
                owner.store.selectTab(s.dragged, window: owner.windowID)
                owner.refresh()
            }
        }
        if let info { restoreCard(info) }
        return nil
    }

    // MARK: The drag image

    /// Arc's SplitDragPreviewView over the panes: a dark card with the tab's icon and title
    /// (1.173.1, measured 216 × 238 pt, black at 90 %).
    static let cardSize = NSSize(width: 216, height: 238)

    private func showCard(_ info: NSDraggingInfo, for payload: Payload) {
        guard let owner else { return }
        if cardDrag != info.draggingSequenceNumber { savedImages = [:]; savedFrames = [:] }
        guard savedImages.isEmpty else { return }
        cardDrag = info.draggingSequenceNumber
        let look = Self.look(of: payload, owner: owner), image = Self.card(title: look.title, icon: look.icon)
        info.enumerateDraggingItems(options: [], for: nil, classes: [NSPasteboardItem.self], searchOptions: [:]) { item, index, _ in
            self.savedImages[index] = item.imageComponents ?? []
            self.savedFrames[index] = item.draggingFrame
            let at = item.draggingFrame
            // Arc's 216 pt card at its size: an `.icon` image would be shrunk to 200 pt (bug-942).
            item.setDraggingFrame(NSRect(x: at.midX - Self.cardSize.width / 2, y: at.midY - Self.cardSize.height / 2,
                                         width: Self.cardSize.width, height: Self.cardSize.height), unscaled: image)
        }
    }

    private func restoreCard(_ info: NSDraggingInfo) {
        guard !savedImages.isEmpty else { return }
        let images = savedImages, frames = savedFrames
        savedImages = [:]
        savedFrames = [:]
        info.enumerateDraggingItems(options: [], for: nil, classes: [NSPasteboardItem.self], searchOptions: [:]) { item, index, _ in
            guard let components = images[index], let frame = frames[index] else { return }
            item.draggingFrame = frame
            item.imageComponentsProvider = { components }
        }
    }

    private static func look(of payload: Payload, owner: MainWindowController) -> (title: String, icon: NSImage?) {
        switch payload {
        case .tab(let id):
            let item = owner.store.item(id)
            return (item?.displayTitle ?? "", item?.tab.flatMap { owner.app.favicons.image(for: $0.url) })
        case .link(let link):
            return (link.title.isEmpty ? (URL(string: link.url)?.host ?? link.url) : link.title, owner.app.favicons.image(for: link.url))
        }
    }

    static let cardFill = NSColor.black.withAlphaComponent(0.9)

    /// The card, or only what is written on it.
    static func card(title: String, icon: NSImage?, filled: Bool = true) -> NSImage {
        NSImage(size: cardSize, flipped: false) { r in
            if filled {
                cardFill.setFill()
                NSBezierPath(roundedRect: r, xRadius: 22, yRadius: 22).fill()
            }
            let iconSize: CGFloat = 16
            let iconRect = NSRect(x: r.midX - iconSize / 2, y: r.midY + 4, width: iconSize, height: iconSize)
            if let icon {
                icon.draw(in: iconRect)
            } else {
                NSColor.white.withAlphaComponent(0.25).setFill()
                NSBezierPath(roundedRect: iconRect, xRadius: 3, yRadius: 3).fill()
            }
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            style.lineBreakMode = .byTruncatingTail
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                                                        .foregroundColor: NSColor.white, .paragraphStyle: style]
            (title as NSString).draw(in: NSRect(x: 16, y: r.midY - 22, width: r.width - 32, height: 16), withAttributes: attrs)
            return true
        }
    }
}
