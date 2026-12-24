import PestoCore
import Testing

struct ToastMessageTests {
    /// The tile says how it went before the words are read.
    @Test func theTilesColourSaysHowItWent() {
        for done in [ToastMessage.copiedURL, .copiedLinks, .copiedMarkdown, .screenshotCopied] { #expect(done.look.tile == .main) }
        for failed in [ToastMessage.captureFailed, .cannotAddPane, .pageNotSaved] { #expect(failed.look.tile == .red) }
        for hint in [ToastMessage.openPageFirst, .nothingToCast, .sidebarKey("⌘S"), .exitFullScreen("⎋")] { #expect(hint.look.tile == .grey) }
        for opens in [ToastMessage.Look.newTab, .restored, .archive] { #expect(opens.tile == .main) }
        #expect(ToastMessage.Look.pesto.symbol == nil)
    }

    /// The key reads as it is printed on a keyboard.
    @Test func escapeIsWrittenOut() {
        let again = ToastMessage.again("⎋", "again to exit full screen", .fullScreen)
        #expect(again.key == "esc")
        #expect(again.spoken == "esc again to exit full screen")
        #expect(ToastMessage.again("⌘S", "again to Hide Sidebar", .key).key == "⌘S")
        #expect(ExclusiveAccessNotice.Toast.pointerHidden.message.spoken == "Your cursor is hidden. Press esc to show it")
        #expect(ExclusiveAccessNotice.Toast.exitFullscreen.message == .exitFullScreen("⎋"))
    }

    @Test func aZoomLevelChangesInPlaceAndAnythingElseRises() {
        let zoom = ToastMessage("110%", .zoom)
        #expect(ToastChange.from(nil, to: zoom) == .drop)
        #expect(ToastChange.from(zoom, to: .init("125%", .zoom)) == .inPlace)
        #expect(ToastChange.from(zoom, to: zoom) == .hop)
        #expect(ToastChange.from(zoom, to: .copiedURL) == .drop)
    }
}
