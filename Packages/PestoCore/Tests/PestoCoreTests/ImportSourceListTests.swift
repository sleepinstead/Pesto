import PestoCore
import Testing

struct ImportSourceListTests {
    static let all = ["arc", "dia", "chrome", "brave", "edge", "opera", "operagx", "vivaldi", "chromium", "helium",
                      "yab", "ardia", "phi", "crest", "firefox", "zen", "safari", "bookmarks-file"]

    /// 7 Dec 2026: Arc, Dia, Zen and Safari first, then the biggest browsers, and the bookmarks file always last.
    static let expected = ["arc", "dia", "zen", "safari", "chrome", "edge", "firefox", "brave", "opera", "operagx", "vivaldi",
                           "chromium", "helium", "yab", "ardia", "phi", "crest", "bookmarks-file"]

    /// One fixed order, whatever this Mac has: what can't be imported stays in its place, dimmed.
    @Test func arcDiaZenSafariThenTheBiggestBrowsers() {
        #expect(ImportSourceList.ordered(Self.all) == Self.expected)
        #expect(ImportSourceList.ordered(Self.all.reversed()) == Self.expected, "Pesto's own list order doesn't matter")
    }

    /// The bookmarks file came right after Safari, ahead of Chrome, on a Mac with only Arc (7 Dec 2026).
    @Test func theBookmarksFileIsAlwaysLast() {
        #expect(ImportSourceList.ordered(Self.all).last == "bookmarks-file")
        #expect(ImportSourceList.ordered(["bookmarks-file", "newbrowser", "arc"]) == ["arc", "newbrowser", "bookmarks-file"],
                "a browser the order doesn't know yet goes after the known ones, still before the file")
    }

    /// What this Mac can import from comes first, in the same order, then the rest dimmed, the file last (bug-1917):
    /// Chrome alone sat in the fourth row, under the fade, and the list didn't look as if it scrolled.
    @Test(.bug(id: "bug-1917"))
    func whatThisMacCanImportComesFirst() {
        let listed = ImportSourceList.ordered(Self.all, importable: ["chrome", "safari", "brave", "bookmarks-file"])
        #expect(Array(listed.prefix(3)) == ["safari", "chrome", "brave"])
        #expect(Array(listed.dropFirst(3).prefix(4)) == ["arc", "dia", "zen", "edge"], "the rest keep the order after them")
        #expect(listed.last == "bookmarks-file")
        #expect(Set(listed) == Set(Self.all))
        #expect(ImportSourceList.ordered(Self.all, importable: []) == Self.expected, "nothing to import: the plain order")
    }
}
