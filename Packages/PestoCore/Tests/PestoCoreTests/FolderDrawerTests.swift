import Testing
@testable import PestoCore

@Suite struct FolderDrawerTests {
    private let rows: [(key: String, depth: Int)] = [
        ("tab", 0), ("work", 0), ("mail", 1), ("docs", 1), ("plan", 2), ("news", 0), ("shop", 1), ("line", 0),
    ]

    @Test func aFolderHoldsWhatIsInItAndTheRowUnderItCloses() {
        let work = FolderDrawer.contents(of: ["work"], in: rows)
        #expect(work.count == 1 && work[0].rows == ["mail", "docs", "plan"] && work[0].under == "news")
        let docs = FolderDrawer.contents(of: ["docs"], in: rows)
        #expect(docs.count == 1 && docs[0].rows == ["plan"] && docs[0].under == "news")
    }

    @Test func twoNextToEachOtherEachHaveTheirOwn() {
        let both = FolderDrawer.contents(of: ["work", "news"], in: rows)
        #expect(both.map(\.rows) == [["mail", "docs", "plan"], ["shop"]] && both.map(\.under) == ["news", "line"])
    }

    @Test func theLastOneHasNothingUnderIt() {
        let last = FolderDrawer.contents(of: ["news"], in: Array(rows.dropLast()))
        #expect(last.count == 1 && last[0].rows == ["shop"] && last[0].under == nil)
        #expect(FolderDrawer.contents(of: [], in: rows).isEmpty)
    }
}
