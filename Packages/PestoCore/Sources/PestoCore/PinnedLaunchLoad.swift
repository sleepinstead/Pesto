import Foundation

/// Settings ▸ General ▸ "Load pinned tabs when Pesto opens" (Pesto's own, not in Arc: asked by the reporter, a Zen user,
/// bug-1283). Off by default: Arc loads a pinned tab when it is first opened. On, once Pesto's windows are up, every
/// Favorite and pinned tab loads behind the open tab, so a web app is ready when it's opened. In sidebar order (each
/// space's Favorites, then its pinned tabs top to bottom, into folders and splits), so the first ones are ready first.
/// Today's tabs aren't loaded.
public enum PinnedLaunchLoad {
    /// The tabs to load under `containers` (each space's Favorites and pinned containers, in the order to load them).
    public static func tabs(in containers: [UUID], item: (UUID) -> SidebarItem?) -> [UUID] {
        var out: [UUID] = [], seen = Set<UUID>()
        func walk(_ id: UUID) {
            guard seen.insert(id).inserted, let item = item(id) else { return }
            if item.isTab { return out.append(id) }
            item.children.forEach(walk)
        }
        for container in containers { item(container)?.children.forEach(walk) }
        return out
    }
}
