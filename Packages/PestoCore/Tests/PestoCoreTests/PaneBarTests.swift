import PestoCore
import Testing

/// The bar over each page's card, alone or in a split.
struct PaneBarTests {
    /// A black strip stood over the space's colour with no tab open.
    @Test func aBarWithoutAPageShowsTheCard() {
        #expect(AppSettings.toolbarHasOwnColor(.normal) && AppSettings.toolbarHasOwnColor(.developer))
        #expect(!AppSettings.toolbarHasOwnColor(.noTab) && !AppSettings.toolbarHasOwnColor(.emptyPane))
    }

    /// The developer bar was 2 pt shorter than the toolbar, so the page jumped when a site turned Developer Mode on.
    @Test func theDeveloperBarIsAsTallAsTheToolbar() {
        #expect(PaneBar.height == 42)
        #expect(PaneBar.developerHeight == PaneBar.height)
    }
}
