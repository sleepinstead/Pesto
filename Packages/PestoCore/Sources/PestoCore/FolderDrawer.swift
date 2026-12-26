/// A folder opens and closes like a drawer: the row under it slides over its contents, or lets them out.
public enum FolderDrawer {
    /// The rows in each of `folders`, and the row under it (nil: the folder is the last one). `rows` run down the list.
    public static func contents<Key: Hashable>(of folders: Set<Key>, in rows: [(key: Key, depth: Int)]) -> [(rows: [Key], under: Key?)] {
        guard !folders.isEmpty else { return [] }
        var drawers: [(rows: [Key], under: Key?)] = []
        var depth: Int?
        for row in rows {
            if let depth, row.depth > depth {
                drawers[drawers.count - 1].rows.append(row.key)
                continue
            }
            if depth != nil { drawers[drawers.count - 1].under = row.key }
            depth = folders.contains(row.key) ? row.depth : nil
            if depth != nil { drawers.append(([], nil)) }
        }
        return drawers
    }
}
