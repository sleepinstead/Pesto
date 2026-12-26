import PestoCore
import Testing

struct ToastMessageTests {
    /// The picture says how it went before the words are read: struck through when it didn't work.
    @Test func whatFailedIsStruckThrough() {
        func crossed(_ m: ToastMessage) -> Bool? { if case .glyph(let g) = m.look { g.isCrossed } else { nil } }
        for failed in [ToastMessage.captureFailed, .captureNotSaved, .cannotAddPane, .pageNotSaved, .noMessages, .cannotInstall, .notInstalled("Journal")] {
            #expect(crossed(failed) == true, "\(failed.text)")
        }
        for other in [ToastMessage.copiedURL, .copiedMarkdown, .copiedQuote, .openPageFirst, .nothingToCast, .sidebarKey("⌘S"), .exitFullScreen("⎋"), .lastPane] {
            #expect(crossed(other) == false, "\(other.text)")
        }
    }

    @Test func theWordsAreShort() {
        #expect(ToastMessage.copiedURL.text == "Link copied")
        #expect(ToastMessage.copiedLinks(3).text == "3 links copied" && ToastMessage.copiedLinks(1) == .copiedURL)
        #expect(ToastMessage.verificationCode("bank.example.com").spoken == "Code for bank.example.com")
        #expect(ToastMessage.installed("Journal") == .init("Journal installed", .letter("J")))
        #expect(["journal.example.com", "“Quotes”", "7up", "—"].map(ToastMessage.initial) == ["J", "Q", "7", "?"])
    }

    /// The key reads as it is printed on a keyboard, after the words.
    @Test func escapeIsWrittenOut() {
        let again = ToastMessage.again("⎋", WindowFullscreenEscape.againText, .glyph(.leaveFullScreen))
        #expect(again.key == "esc")
        #expect(again.spoken == "Press again to leave esc")
        #expect(ToastMessage.sidebarKey("⌘S").spoken == "Show the sidebar ⌘S")
        #expect(ExclusiveAccessNotice.Toast.pointerHidden.message.spoken == "Show the pointer esc")
        #expect(ExclusiveAccessNotice.Toast.exitFullscreen.message == .exitFullScreen("⎋"))
    }

    @Test func onlyAZoomLevelRolls() {
        #expect(ToastMessage.zoom("110%").percent == 110)
        #expect(ToastMessage.copiedLinks(3).percent == nil && ToastMessage.copiedURL.percent == nil)
    }

    /// Long enough to read, and longer with something to press.
    @Test func aToastStaysAMoment() {
        #expect(ToastMessage.copiedMarkdown.stays(hasButton: false) == 2)
        #expect(ToastMessage.zoom("110%").stays(hasButton: true) == ToastMessage.pressTime)
        // The next press of a key counts for as long as the toast that offers it is up.
        #expect(ToastMessage.again("⎋", WindowFullscreenEscape.againText, .glyph(.leaveFullScreen)).stays(hasButton: false) == ToastMessage.pressTime)
    }
}
