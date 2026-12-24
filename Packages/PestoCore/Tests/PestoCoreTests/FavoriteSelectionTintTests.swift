import Testing
import PestoCore

/// The colour an open favorite's rim takes from its site's icon (bug-1048).
struct FavoriteSelectionTintTests {
    @Test func theMostCommonHueWins() {
        // Three red pixels, one half-clear (premultiplied), and a blue one.
        let pixels: [UInt8] = [255, 0, 0, 255, 128, 0, 0, 128, 255, 0, 0, 255, 0, 0, 255, 255]
        #expect(FavoriteSelectionTint.mainColor(rgba: pixels, width: 2, height: 2) == "#FF0000")
    }

    @Test func whiteAndTransparentPixelsDoNotDiluteTheLogo() {
        let pixels: [UInt8] = [255, 255, 255, 255, 0, 0, 0, 0, 128, 0, 0, 128, 255, 255, 255, 255]
        #expect(FavoriteSelectionTint.mainColor(rgba: pixels, width: 2, height: 2) == "#FF0000")
    }

    @Test func anIconWithoutColourHasNone() {
        #expect(FavoriteSelectionTint.mainColor(rgba: [], width: 0, height: 0) == nil)
        #expect(FavoriteSelectionTint.mainColor(rgba: [255, 255, 255, 255], width: 1, height: 1) == nil)
        #expect(FavoriteSelectionTint.mainColor(rgba: [0, 0, 0, 255], width: 1, height: 1) == nil)
        #expect(FavoriteSelectionTint.mainColor(rgba: [255], width: 4, height: 4) == nil)
    }
}
