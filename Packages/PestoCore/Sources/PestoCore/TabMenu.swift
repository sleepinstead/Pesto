import Foundation

/// The menu on a tab's row, in Dia's order and words: what the tab is called, where it goes, its link, then closing it. What
/// is seldom used is under More, so the menu stays short.
public enum TabMenu {
    public enum Row: Equatable, Sendable {
        case rename, pageTitle, changeIcon, siteIcon
        case pin, favorite, duplicate, mute
        case split, newGroup, moveToGroup, moveToFolder, moveToSpace
        case copyLink, share, editPinnedURL, deleteNote
        case more([Row])
        case close, closeOthers, closeBelow
        // Under More.
        case container, searchEngine, cast, unload
    }

    /// What the tab is and what it can do now.
    public struct Tab: Equatable, Sendable {
        public var pinned = false, isWeb = true, isNote = false, isLive = false
        /// Named by hand, with an icon picked for it.
        public var named = false, ownIcon = false
        /// Open folders on cards: groups in place of folders.
        public var cards = false
        /// In a window of its own there is nothing to pin to, and no space's folders.
        public var ownWindow = false
        /// Add Split View on the open tab, Open in Split View on another in the same space.
        public var splits = true

        public init() {}
    }

    public static func sections(_ t: Tab) -> [[Row]] {
        let name: [Row] = [.rename] + (t.named ? [.pageTitle] : []) + [.changeIcon] + (t.ownIcon ? [.siteIcon] : [])
        let keep: [Row] = (t.ownWindow ? [] : [.pin, .favorite]) + [.duplicate, .mute]
        let place: [Row] = (t.splits ? [.split] : []) + (t.cards ? [.newGroup, .moveToGroup] : t.ownWindow ? [] : [.moveToFolder]) + [.moveToSpace]
        let link: [Row] = [.copyLink] + (t.isWeb ? [.share] : []) + (t.pinned && !t.isLive ? [.editPinnedURL] : []) + (t.isNote ? [.deleteNote] : [])
        let more: [Row] = [.container] + (t.isWeb ? [.searchEngine, .cast] : []) + [.unload]
        return [name, keep, place, link + [.more(more)], [.close] + (t.pinned ? [] : [.closeOthers, .closeBelow])]
    }
}

/// ⌘N: a window with tabs of its own, as in Dia. The spaces live in the first window, so while that one isn't open ⌘N
/// brings it back instead.
public enum NewWindow {
    public enum Kind: Equatable, Sendable { case spaces, ownTabs, incognito }

    /// `spacesShown`: a window with the spaces is on screen or in the Dock. `forSpace`: a link asked for one space, which only
    /// a window with the spaces can show.
    public static func kind(incognito: Bool, spacesShown: Bool, forSpace: Bool) -> Kind {
        incognito ? .incognito : spacesShown && !forSpace ? .ownTabs : .spaces
    }
}
