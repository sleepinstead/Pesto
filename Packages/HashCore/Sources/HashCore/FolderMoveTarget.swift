import Foundation

/// A folder the command bar offers to move the open tab into (bug-1040).
///
/// Arc 1.174.3 (offline copy of a real sidebar, read over AX, 1 Dec 2026): on the open tab, the bar offers every folder
/// in every space, nested ones too, as "Pin to" and the folder's path from its space, "Pin to Personal / Blandet / Release",
/// found by the folder's name. Picking one puts the tab last in that folder, and a folder in another space takes the
/// window there. A tab group is Today's, so it isn't offered.
public struct FolderMoveTarget: Equatable, Sendable {
    public let folderID: UUID
    public let spaceID: UUID
    /// The profile's name, each folder above this one, then its own name.
    public let path: [String]

    /// The profile's name is in the title: there is more than one.
    public let namesProfile: Bool

    public init(folderID: UUID, spaceID: UUID, path: [String], namesProfile: Bool = true) {
        self.folderID = folderID
        self.spaceID = spaceID
        self.path = path
        self.namesProfile = namesProfile
    }

    /// The folder's own name, which the bar matches what's typed against.
    public var name: String { path.last ?? "" }

    /// Arc's row: "Pin to Personal / Blandet / Release".
    public var title: String { Self.titlePrefix + shownPath }
    private var shownPath: String { path.dropFirst(namesProfile ? 0 : 1).joined(separator: " / ") }
    public static let titlePrefix = "Pin to "

    /// How well the command bar's typed text `query` (lower case) finds this row: 80 when it starts the folder's own
    /// name, 68 when it starts a later word of it, 70 when it's the row's own words, "pin to" and then the start of the
    /// name or of the path after it ("pin to rel", "pin to work / bl"; bug-1832). 0 otherwise: a parent's name doesn't
    /// find the folders inside it, and "pin" alone (Pin Tab's word) doesn't list every folder, though "pin to" does.
    public func score(query: String) -> Double {
        guard !query.isEmpty else { return 0 }
        let name = name.lowercased()
        if name.hasPrefix(query) { return 80 }
        if name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(query) }) { return 68 }
        let prefix = Self.titlePrefix.lowercased()
        let typed = query.hasSuffix(" ") ? query : query + " "
        guard typed.hasPrefix(prefix) else { return 0 }
        let rest = String(typed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        if rest.isEmpty || name.hasPrefix(rest) { return 70 }
        return shownPath.lowercased().hasPrefix(rest) ? 70 : 0
    }

    /// How deep the folder sits in its space's pinned section: 0 at the top, 1 inside a folder, and so on.
    public var depth: Int { max(0, path.count - 2) }

    /// The tab's right-click menu ▸ Move to Folder (bug-987, the owner's call, 1 Dec 2026; Arc's tab menu only had
    /// Move to for spaces, Zen's has this): the folders of the tab's own space, each nested one right after its parent,
    /// shown indented by `depth` under its own name.
    public static func menu(in space: Space, children: (UUID) -> [SidebarItem]) -> [FolderMoveTarget] {
        all(in: [space], children: children)
    }

    /// Every folder under each space's pinned section, in sidebar order (a folder before the ones inside it), with its
    /// path. `children` is the sidebar's children of an item.
    public static func all(in spaces: [Space], children: (UUID) -> [SidebarItem]) -> [FolderMoveTarget] {
        var out: [FolderMoveTarget] = []
        for space in spaces {
            func collect(_ parent: UUID, _ above: [String]) {
                for item in children(parent) where item.isFolder && !item.isTabGroup {
                    let path = above + [item.displayTitle]
                    out.append(FolderMoveTarget(folderID: item.id, spaceID: space.id, path: path, namesProfile: spaces.count > 1))
                    collect(item.id, path)
                }
            }
            collect(space.pinnedContainerID, [space.title])
        }
        return out
    }
}
