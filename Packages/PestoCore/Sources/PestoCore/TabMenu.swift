import Foundation

/// The menu on a tab's row: what it is called and where it is kept, where it goes, its link, then closing it. Only what is used
/// every day (the owner, 24 Dec 2026); the rest is under More, so the menu stays short.
public enum TabMenu {
    public indirect enum Row: Equatable, Sendable {
        case rename, pin, favorite, duplicate
        case split
        /// One submenu for all the places a tab can go.
        case moveTo([Row]), moveToFolder, moveToSpace
        case copyLink
        case more([[Row]])
        case close
        // Under More.
        case pageTitle, changeIcon, siteIcon, mute, share, editPinnedURL, deleteNote, container, cast, unload, closeOthers, closeBelow
    }

    /// What the tab is and what it can do now.
    public struct Tab: Equatable, Sendable {
        public var pinned = false, isWeb = true, isNote = false
        /// Named by hand, with an icon picked for it.
        public var named = false, ownIcon = false
        /// In a window of its own there is nothing to pin to, and no space's folders.
        public var ownWindow = false
        /// Add Split View on the open tab, Open in Split View on another in the same space.
        public var splits = true

        public init() {}
    }

    public static func sections(_ t: Tab) -> [[Row]] {
        let keep: [Row] = [.rename] + (t.ownWindow ? [] : [.pin, .favorite]) + [.duplicate]
        let place: [Row] = t.ownWindow ? [.moveToSpace] : [.moveTo([.moveToFolder, .moveToSpace])]
        let look: [Row] = (t.named ? [.pageTitle] : []) + [.changeIcon] + (t.ownIcon ? [.siteIcon] : [])
        let page: [Row] = [.mute] + (t.isWeb ? [.share] : []) + (t.pinned ? [.editPinnedURL] : []) + (t.isNote ? [.deleteNote] : [])
        let load: [Row] = [.container] + (t.isWeb ? [.cast] : []) + [.unload]
        let more: [[Row]] = [look, page, load] + (t.pinned ? [] : [[.closeOthers, .closeBelow]])
        return [keep, (t.splits ? [.split] : []) + place, [.copyLink, .more(more)], [.close]]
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
