import Foundation

/// The menu on a favorite's tile, as a tab's (TabMenu): its name and where it is kept, where it goes, its link, then closing it.
public enum FavoriteMenu {
    public indirect enum Row: Equatable, Sendable {
        case rename, unfavorite, duplicate
        case split, moveToProfile
        case copyLink, more([[Row]])
        case close, remove
        // Under More.
        case changeIcon, siteIcon, tileColor, calendar, badge, mute, share, editPinnedURL, unload
    }

    /// What the favorite is and what it can do now.
    public struct Tile: Equatable, Sendable {
        public var isWeb = true, ownIcon = false
        /// Kept by a profile for all its spaces: it has no space's Pinned to go back to, only another profile.
        public var shared = false
        /// A calendar's tile shows the next meeting, a mail's or a messenger's its unread count.
        public var calendar = false, badge = false
        /// Another tab is open to put it beside, or it is the open one.
        public var splits = true
        /// Its page is loaded, so there is something to close.
        public var loaded = false

        public init() {}
    }

    public static func sections(_ t: Tile) -> [[Row]] {
        let keep: [Row] = [.rename] + (t.shared ? [] : [.unfavorite]) + [.duplicate]
        let place: [Row] = (t.splits ? [.split] : []) + (t.shared ? [.moveToProfile] : [])
        let look: [Row] = [.changeIcon] + (t.ownIcon ? [.siteIcon] : []) + [.tileColor]
        let shows: [Row] = (t.calendar ? [.calendar] : []) + (t.badge ? [.badge] : [])
        let page: [Row] = [.mute] + (t.isWeb ? [.share] : []) + [.editPinnedURL]
        let more = [look, shows, page, [.unload]].filter { !$0.isEmpty }
        return [keep, place, [.copyLink, .more(more)], (t.loaded ? [.close] : []) + [.remove]].filter { !$0.isEmpty }
    }
}

/// The menu on a folder's row.
public enum FolderMenu {
    public indirect enum Row: Equatable, Sendable {
        case rename, changeIcon, iconColor
        case newTab, newFolder, duplicate
        case moveToSpace, copyLinks, share
        case more([[Row]])
        case delete
    }

    public static let sections: [[Row]] = [
        [.rename, .changeIcon],
        [.newTab, .moveToSpace, .more([[.iconColor], [.newFolder, .duplicate], [.copyLinks, .share]])],
        [.delete],
    ]
}

/// The menu on a split's row or tile, its tabs each with a submenu in the middle.
public enum SplitMenu {
    public indirect enum Row: Equatable, Sendable {
        case rename, resetName, changeIcon
        case addTab, orientation, separate
        case panes
        case duplicate, moveToSpace, share
        case more([[Row]])
        case close, closeOthers, closeBelow, remove
    }

    /// `renamed`: it has a name or an icon of its own. `onTile`: a favorite's tile, whose icon is its tabs'.
    public static func sections(renamed: Bool, onTile: Bool, pinned: Bool, open: Bool) -> [[Row]] {
        let more: [[Row]] = (renamed ? [[.resetName]] : []) + [[.duplicate, .share]] + (pinned ? [] : [[.closeBelow]])
        return [[.rename] + (onTile ? [] : [.changeIcon]), [.addTab, .orientation, .separate], [.panes], [.moveToSpace, .more(more)],
                pinned ? (open ? [.close] : []) + [.remove] : [.remove, .closeOthers]]
    }

    /// What turning a split round makes of it: `.horizontal` has its panes side by side.
    public static func orientationTitle(_ now: SplitOrientation?) -> String {
        now == .vertical ? "Arrange Side by Side" : "Arrange Top to Bottom"
    }
}

/// The menu on one pane of a split, from the dots in its toolbar. Its link is in the address beside them.
public enum PaneMenu {
    public enum Row: Equatable, Sendable { case layouts, flip, swap, separate, minimize, close }

    /// `layouts`: Side by Side, Stacked and the rest are offered, which leaves nothing for Flip to do.
    public static func sections(layouts: Bool) -> [[Row]] {
        layouts ? [[.layouts], [.swap, .separate], [.minimize, .close]] : [[.flip, .swap, .separate], [.minimize, .close]]
    }
}
