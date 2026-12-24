import PestoCore
import Testing

/// A Peek opened by a link that only downloads (bug-1756).
struct PeekDownloadTests {
    /// The link's Peek loaded nothing, then its download started: it closes, as Arc's does.
    @Test(.bug(id: "bug-1756"))
    func aBlankPeekClosesAsItsDownloadStarts() {
        #expect(PeekDownload.closesPeek(isPeek: true, closing: false, pageCommitted: false))
    }

    /// A Peek showing a page keeps it when the page downloads something; one already closing isn't closed again; a
    /// Little Window isn't a Peek.
    @Test func aPeekWithAPageStays() {
        #expect(!PeekDownload.closesPeek(isPeek: true, closing: false, pageCommitted: true))
        #expect(!PeekDownload.closesPeek(isPeek: true, closing: true, pageCommitted: false))
        #expect(!PeekDownload.closesPeek(isPeek: false, closing: false, pageCommitted: false))
    }

    /// A tab opened by a link that only downloads stayed in the sidebar, blank.
    @Test func aBlankTabClosesOnceItsDownloadHasAPlace() {
        func closes(pinned: Bool = false, committed: Bool = false, back: Bool = false, starts: Int = 1, placed: Bool = true) -> Bool {
            PeekDownload.closesTab(pinned: pinned, pageCommitted: committed, canGoBack: back, navigationStarts: starts, placed: placed)
        }
        #expect(closes())
        #expect(!closes(placed: false), "the save panel is still open")
        #expect(!closes(committed: true), "a page that downloads something stays")
        #expect(!closes(back: true))
        #expect(!closes(starts: 2), "a page stood there before this address")
        #expect(!closes(pinned: true))
    }
}
