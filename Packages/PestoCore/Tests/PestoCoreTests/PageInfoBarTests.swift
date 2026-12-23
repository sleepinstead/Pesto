import PestoCore
import Foundation
import Testing

struct PageInfoBarTests {
    /// The debugger bar as the engine reports it: a message, Cancel and a ✕ (bug-241).
    @Test(.bug(id: "bug-241"))
    func decodesTheDebuggerBar() {
        let entry: [String: Any] = ["id": NSNumber(value: 4_377_000), "message": "“Playwright” started debugging this browser",
                                    "cancel": "Cancel", "closeable": NSNumber(value: true)]
        let bar = PageInfoBar(entry)
        #expect(bar == PageInfoBar(id: 4_377_000, message: "“Playwright” started debugging this browser", cancel: "Cancel"))
        #expect(PageInfoBar.inset(for: [bar!]) == 56)
        #expect(PageInfoBar.inset(for: [bar!, bar!]) == 106)
        #expect(PageInfoBar.inset(for: []) == 0)
    }

    @Test func aButtonThatStopsSomethingIsRed() {
        let sharing = PageInfoBar(id: 1, message: "Sharing this tab", ok: "Stop sharing", cancel: "Share this tab instead")
        #expect(sharing.kind(of: "Stop sharing") == .hue(.red) && sharing.kind(of: "Share this tab instead") == .grey)
        let ask = PageInfoBar(id: 2, message: "Allow?", ok: "Allow", cancel: "Cancel")
        #expect(ask.kind(of: "Allow") == .hue(.blue) && ask.kind(of: "Cancel") == .grey)
    }

    @Test func refusesBarsWithoutIdOrMessageAndDropsEmptyTitles() {
        #expect(PageInfoBar(["message": "x"]) == nil)
        #expect(PageInfoBar(["id": 1, "message": ""]) == nil)
        let bar = PageInfoBar(["id": 2, "message": "Allow?", "ok": "Allow", "cancel": "", "link": "", "closeable": false])
        #expect(bar?.ok == "Allow" && bar?.cancel == nil && bar?.link == nil && bar?.closeable == false)
    }
}
