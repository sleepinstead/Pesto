import PestoCore
import Foundation
import Testing

/// Sites kept light (bug-1452): the Site Control Center's Dark Website row and Settings' list leave a site's pages as the
/// site draws them while Dark websites is on.
struct DarkWebsitesKeptLightTests {
    @Test(.bug(id: "bug-1452"))
    func theRowTogglesTheSiteWithItsSubdomains() {
        var s = AppSettings()
        s.darkenWebsites = true
        #expect(s.lightWebsites == nil && !s.keepsLight(url: "https://www.example.com/a"))
        // Off for the site: example.com joins the list, www. dropped, its subdomains included.
        s.toggleDarkWebsite(url: "https://www.example.com/a")
        #expect(s.lightWebsites?.map(\.host) == ["example.com"])
        #expect(s.keepsLight(url: "https://www.example.com/b"))
        #expect(s.keepsLight(url: "https://docs.example.com/"))
        #expect(s.keepsLight(url: "https://example.com/"))
        #expect(!s.keepsLight(url: "https://notexample.com/"))
        #expect(!s.keepsLight(url: "https://other.test/"))
        // A page on a subdomain turns it back on: every entry keeping it light goes, and nil once empty.
        s.toggleDarkWebsite(url: "https://docs.example.com/")
        #expect(s.lightWebsites == nil)
        #expect(!s.keepsLight(url: "https://www.example.com/"))
        // A page with no web host changes nothing.
        s.toggleDarkWebsite(url: "about:blank")
        s.toggleDarkWebsite(url: "file:///Users/x/a.html")
        #expect(s.lightWebsites == nil)
    }

    @Test(.bug(id: "bug-1452"))
    func pagesGetTheStylesheetOnlyWhileDarkWebsitesIsOn() {
        var s = AppSettings()
        s.lightWebsites = [KeepActiveSite(host: "example.com")]
        // Dark websites off: nothing to opt out of, and an earlier sheet is emptied.
        #expect(s.keptLightCSS(url: "https://example.com/") == "")
        s.darkenWebsites = true
        #expect(s.keptLightCSS(url: "https://example.com/") == KeptLightPage.css)
        #expect(s.keptLightCSS(url: "https://other.test/") == "")
        // Blink's auto dark mode leaves `only light` alone; :where keeps a site's own color-scheme winning.
        #expect(KeptLightPage.css.contains(":where(:root)") && KeptLightPage.css.contains("only light"))
        let script = KeptLightPage.script(KeptLightPage.css)
        #expect(script.contains("window.__pestoKeptLight") && script.contains("adoptedStyleSheets"))
        #expect(script.contains("meta[name=\"color-scheme\" i]"), "a page offering its own dark look keeps it")
        #expect(KeptLightPage.script("").contains("const css=[\"\"][0]"))
    }

    /// settings.json: nil writes nothing, so files saved before the list load and save as they were; a list round-trips,
    /// and stays out of usage reports.
    @Test(.bug(id: "bug-1452"))
    func keptInSettingsAndNeverReported() throws {
        let plain = try JSONEncoder().encode(AppSettings())
        #expect(!String(decoding: plain, as: UTF8.self).contains("lightWebsites"))
        let old = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(old.lightWebsites == nil)
        var s = AppSettings()
        s.toggleDarkWebsite(url: "https://example.com/")
        let saved = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        #expect(saved.lightWebsites?.map(\.host) == ["example.com"])
        // A list written by hand with hosts alone still loads.
        let hand = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"lightWebsites":[{"host":"a.test"}]}"#.utf8))
        #expect(hand.keepsLight(url: "https://www.a.test/"))
    }
}

/// Create a new Profile's line about sync (bug-1453).
struct ProfileSyncNoteTests {
    @Test(.bug(id: "bug-1453"))
    func saysWhatSyncCarries() {
        let off = ProfileSyncNote.runs(syncOn: false)
        #expect(off.lead + off.bold + off.tail == "Profiles are not synced between computers.", "Arc's line while Sync is off")
        #expect(off.bold == "not synced")
        let on = ProfileSyncNote.runs(syncOn: true)
        #expect(!(on.lead + on.bold + on.tail).contains("not synced"))
        #expect(on.bold == "sync" && on.tail.contains("logins") && on.tail.contains("history"))
    }
}
