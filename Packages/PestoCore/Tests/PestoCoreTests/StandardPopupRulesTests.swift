import Foundation
import Testing
@testable import PestoCore

/// Standard stops the ad tabs a click opens (20 Dec 2026, after bug-2199): while the built-in lists are on, Pesto
/// fetches EasyList and uses only its `$popup` rules. The test popup-filter-standard runs it in Pesto.
@Suite struct StandardPopupRulesTests {
    @Test func easyListIsFetchedWhileTheBuiltInListsAreOn() {
        let easyList = "https://easylist.to/easylist/easylist.txt"
        #expect(StandardPopupRules.sources == [easyList])
        #expect(StandardPopupRules.addresses(builtInSources: ["adaway", "anudeep"], subscribed: []) == [easyList])
        #expect(StandardPopupRules.addresses(builtInSources: ["anudeep"], subscribed: []) == [easyList])
        // Ad blocking off: nothing fetched.
        #expect(StandardPopupRules.addresses(builtInSources: [], subscribed: []).isEmpty)
        // Strict subscribes to EasyList already, and runs it whole.
        #expect(StandardPopupRules.addresses(builtInSources: ["adaway"], subscribed: DesktopFilterList.strictAddresses).isEmpty)
    }

    @Test func onlyThePopupRulesRun() {
        let text = """
        ! Lines in EasyList's forms.
        ||popads.example^$popup
        ||adsterra.example^$popup,third-party
        /redirect-ad/*$popup,domain=streams.example
        @@||popads.example/allowed^$popup
        ||popads.example/off^$popup,badfilter
        ||ads.example^
        ||tracker.example^$third-party
        ##.ad-banner
        example.com##.sponsored
        """
        let list = DesktopHidingRules.read(text, address: StandardPopupRules.sources[0], fetched: .distantPast)
        #expect(StandardPopupRules.rules(list) == [
            "||popads.example^$popup",
            "||adsterra.example^$popup,third-party",
            "/redirect-ad/*$popup,domain=streams.example",
            "@@||popads.example/allowed^$popup",
            "||popads.example/off^$popup,badfilter",
        ])
        let filters = PopupFilters(lines: StandardPopupRules.rules(list))
        #expect(filters.blocks(url: "https://cdn.popads.example/serve", opener: "https://streams.example/watch"))
        #expect(filters.blocks(url: "https://adsterra.example/go", opener: "https://streams.example/watch"))
        #expect(!filters.blocks(url: "https://popads.example/allowed", opener: "https://streams.example/watch"))
        // A network rule isn't one for pop-ups: a tab to ads.example still opens.
        #expect(!filters.blocks(url: "https://ads.example/page", opener: "https://streams.example/watch"))
    }
}
