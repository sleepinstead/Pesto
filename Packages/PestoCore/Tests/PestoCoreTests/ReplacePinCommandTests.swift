import Testing
@testable import PestoCore

@Suite struct ReplacePinCommandTests {
    @Test(.bug(id: "bug-1537"))
    func offeredOnlyForAPinThatLeftItsPage() {
        let away = (url: "https://lexware.de/rechnungen", saved: "https://lexware.de")
        #expect(ReplacePinCommand.offered(pinned: true, url: away.url, savedURL: away.saved))
        // On its pinned page there is nothing to replace.
        #expect(!ReplacePinCommand.offered(pinned: true, url: away.saved, savedURL: away.saved))
        // A Today tab has no pin.
        #expect(!ReplacePinCommand.offered(pinned: false, url: away.url, savedURL: away.saved))
        #expect(!ReplacePinCommand.offered(pinned: true, url: away.url, savedURL: ""))
        #expect(!ReplacePinCommand.offered(pinned: true, url: "", savedURL: away.saved))
    }

    @Test(.bug(id: "bug-1537"))
    func arcsNameAndWords() {
        #expect(ReplacePinCommand.title == "Replace Pin with Current Page")
        #expect(ReplacePinCommand.triggers.contains("replace"))
        #expect(ReplacePinCommand.triggers.contains("pin"))
    }
}
