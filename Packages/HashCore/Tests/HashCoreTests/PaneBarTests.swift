import HashCore
import Testing

/// The bar over each page's card, alone or in a split.
struct PaneBarTests {
    /// A black strip stood over the space's colour with no tab open.
    @Test func aBarWithoutAPageShowsTheCard() {
        #expect(AppSettings.toolbarHasOwnColor(.normal) && AppSettings.toolbarHasOwnColor(.developer))
        #expect(!AppSettings.toolbarHasOwnColor(.noTab) && !AppSettings.toolbarHasOwnColor(.emptyPane))
    }
}
