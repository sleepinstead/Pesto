import Foundation

/// The menu on a favorite's tile, in the order of a tab's (TabMenu): its name and look, where it is kept, where it goes, its
/// link, then closing it.
public enum FavoriteMenu {
    public enum Row: Equatable, Sendable {
        case rename, changeIcon, siteIcon, tileColor, calendar
        case unfavorite, duplicate, mute
        case split, moveToProfile
        case copyLink, share, editPinnedURL
        case more([Row]), badge, unload
        case close, remove
    }

    /// What the favorite is and what it can do now.
    public struct Tile: Equatable, Sendable {
        public var isWeb = true, isLive = false, ownIcon = false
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
        let name: [Row] = [.rename, .changeIcon] + (t.ownIcon ? [.siteIcon] : []) + [.tileColor] + (t.calendar ? [.calendar] : [])
        let keep: [Row] = (t.shared ? [] : [.unfavorite]) + [.duplicate, .mute]
        let place: [Row] = (t.splits ? [.split] : []) + (t.shared ? [.moveToProfile] : [])
        let link: [Row] = [.copyLink] + (t.isWeb ? [.share] : []) + (t.isLive ? [] : [.editPinnedURL])
        let more: [Row] = (t.badge ? [.badge] : []) + [.unload]
        return [name, keep, place, link + [.more(more)], (t.loaded ? [.close] : []) + [.remove]].filter { !$0.isEmpty }
    }
}

/// The menu on a folder's row. A live folder fills itself, so nothing is put in it by hand.
public enum FolderMenu {
    public enum Row: Equatable, Sendable {
        case rename, changeIcon, iconColor, source
        case newTab, newFolder, duplicate
        case moveToSpace, copyLinks, copyMarkdown, share
        case delete
    }

    public static func sections(live: Bool) -> [[Row]] {
        live ? [[.source], [.rename, .iconColor], [.moveToSpace, .copyMarkdown], [.delete]]
            : [[.rename, .changeIcon, .iconColor], [.newTab, .newFolder, .duplicate], [.moveToSpace, .copyLinks, .share], [.delete]]
    }
}

/// The menu on a split's row or tile, its tabs each with a submenu in the middle.
public enum SplitMenu {
    public enum Row: Equatable, Sendable {
        case rename, resetName, changeIcon
        case addTab, orientation, separate
        case panes
        case duplicate, moveToSpace, share
        case close, closeOthers, closeBelow, remove
    }

    /// `renamed`: it has a name or an icon of its own. `onTile`: a favorite's tile, whose icon is its tabs'.
    public static func sections(renamed: Bool, onTile: Bool, pinned: Bool, open: Bool) -> [[Row]] {
        [[.rename] + (onTile ? [] : [.changeIcon]) + (renamed ? [.resetName] : []),
         [.addTab, .orientation, .separate], [.panes], [.duplicate, .moveToSpace, .share],
         pinned ? (open ? [.close] : []) + [.remove] : [.remove, .closeOthers, .closeBelow]]
    }

    /// What turning a split round makes of it: `.horizontal` has its panes side by side.
    public static func orientationTitle(_ now: SplitOrientation?) -> String {
        now == .vertical ? "Arrange Side by Side" : "Arrange Top to Bottom"
    }
}
