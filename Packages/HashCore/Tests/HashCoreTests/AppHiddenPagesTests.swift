import HashCore
import Testing

/// Pages shown in Hash's windows stop drawing while Hash is hidden (bug-1912).
struct AppHiddenPagesTests {
    /// Hidden (⌘H), a shown page's view is hidden as a background tab's is, so it draws nothing and its document is
    /// hidden, as in Chrome; shown again, it draws. A page in a video's own full-screen Space is left to that Space.
    @Test(.bug(id: "bug-1912"))
    func aShownPageIsHiddenWhileHashIsHidden() {
        #expect(AppHiddenPages.viewHidden(appHidden: true, inOwnSpace: false))
        #expect(!AppHiddenPages.viewHidden(appHidden: false, inOwnSpace: false))
        #expect(!AppHiddenPages.viewHidden(appHidden: true, inOwnSpace: true))
    }
}
