import Foundation
import Testing
@testable import PestoCore

@Suite struct SiteMuteTests {
    private func tab(_ url: String, muted: Bool = false) -> TabData {
        var t = TabData(url: url)
        t.muted = muted
        return t
    }

    @Test func everyPageOfAMutedSiteIsSilent() {
        var s = AppSettings()
        s.setSiteMuted(true, url: "https://www.example.com/watch?v=1")
        #expect(s.isMuted(tab("https://example.com/other")))
        #expect(!s.isMuted(tab("https://example.org/")))
        #expect(s.isMuted(tab("https://example.org/", muted: true)))
    }

    @Test func mutingTwiceIsOneSiteAndUnmutingEndsIt() {
        var s = AppSettings()
        s.setSiteMuted(true, url: "https://example.com/")
        s.setSiteMuted(true, url: "https://example.com/again")
        #expect(s.mutedSites == ["example.com"])
        s.setSiteMuted(false, url: "https://example.com/")
        #expect(s.mutedSites == [])
    }

    @Test func onlyWebPagesHaveASite() {
        var s = AppSettings()
        s.setSiteMuted(true, url: "about:blank")
        s.setSiteMuted(true, url: "file:///tmp/a.html")
        #expect(s.mutedSites == [])
    }

    @Test func itIsSavedAndOlderSettingsHaveNone() throws {
        var s = AppSettings()
        s.setSiteMuted(true, url: "https://example.com/")
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s)).mutedSites == ["example.com"])
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).mutedSites == [])
    }
}

@Suite struct NewTabClickTests {
    @Test func eachKeyHasItsOwn() {
        #expect(NewTabClick.of(command: false, option: false, canPaste: true, canSplit: true) == .open)
        #expect(NewTabClick.of(command: true, option: false, canPaste: true, canSplit: true) == .paste)
        #expect(NewTabClick.of(command: false, option: true, canPaste: true, canSplit: true) == .split)
        #expect(NewTabClick.of(command: true, option: true, canPaste: true, canSplit: true) == .open)
    }

    @Test func withNothingToDoItOpensTheBar() {
        #expect(NewTabClick.of(command: true, option: false, canPaste: false, canSplit: true) == .open)
        #expect(NewTabClick.of(command: false, option: true, canPaste: false, canSplit: false) == .open)
    }
}
