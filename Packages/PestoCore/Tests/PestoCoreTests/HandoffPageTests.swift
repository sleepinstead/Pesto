import PestoCore
import Foundation
import Testing

/// What Pesto hands off to an iPhone (bug-745): the front page's web address, never an incognito window's.
struct HandoffPageTests {
    @Test(.bug(id: "bug-745"))
    func aWebPageIsOfferedToOtherDevices() {
        #expect(HandoffPage.url(for: "https://github.com/example/pesto/issues/745", offTheRecord: false)?.absoluteString
            == "https://github.com/example/pesto/issues/745")
        #expect(HandoffPage.url(for: "http://127.0.0.1:8080/page.html?n=1", offTheRecord: false)?.host == "127.0.0.1")
        #expect(HandoffPage.url(for: "HTTPS://Example.com/", offTheRecord: false) != nil)
    }

    @Test func handoffKeepsEscapesInFilteredPages() {
        let address = "https://example.org/items?filter[]=red%20blue&sku=A%26B#tab|one%2Ftwo"
        #expect(HandoffPage.url(for: address, offTheRecord: false)?.absoluteString
            == "https://example.org/items?filter%5B%5D=red%20blue&sku=A%26B#tab%7Cone%2Ftwo")
    }

    @Test(.bug(id: "bug-745"))
    func pagesAnIPhoneCantOpenAndIncognitoOnesStayOnTheMac() {
        #expect(HandoffPage.url(for: "https://example.com/", offTheRecord: true) == nil)
        for address in ["chrome://settings", "pesto://newtab", "file:///Users/x/a.html", "data:text/html,hi", "about:blank",
                        "chrome-extension://abc/popup.html", "", "https://", "not a url"] {
            #expect(HandoffPage.url(for: address, offTheRecord: false) == nil, "\(address)")
        }
    }
}
