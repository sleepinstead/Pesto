import Foundation

/// What the import lists down its left side.
public enum ImportSourceList {
    /// The list's order (7 Dec 2026): Arc, Dia, Zen and Safari, then the biggest browsers, then the
    /// small ones, and the bookmarks file always last.
    public static let order = ["arc", "dia", "zen", "safari", "chrome", "edge", "firefox", "brave", "opera", "operagx",
                               "vivaldi", "chromium", "helium", "yab", "ardia", "phi", "crest"]
    public static let bookmarksFile = "bookmarks-file"

    /// Every browser Pesto can import from, in `order`: a browser `order` doesn't know yet comes after the known ones,
    /// and the bookmarks file after everything. With `importable` (what this Mac has something to bring over from),
    /// those come first, each part still in `order`, and the rest follow dimmed (18 Dec 2026, bug-1917: on a
    /// Mac with Chrome only, Chrome sat in the fourth row under the fade, below eight dimmed browsers).
    public static func ordered(_ ids: [String], importable: Set<String>? = nil) -> [String] {
        let known = order.filter(ids.contains)
        let unknown = ids.filter { !order.contains($0) && $0 != bookmarksFile }
        var browsers = known + unknown
        if let importable {
            browsers = browsers.filter(importable.contains) + browsers.filter { !importable.contains($0) }
        }
        return browsers + (ids.contains(bookmarksFile) ? [bookmarksFile] : [])
    }
}
