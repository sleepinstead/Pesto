import PestoCore
import Testing

struct PageDialogTests {
    @Test func aPagesAlertHasOneButtonThatReturnAndEscPress() {
        let alert = PageDialog.actions(accept: "OK", cancel: nil)
        #expect(alert.buttons.map(\.title) == ["OK"])
        #expect(alert.defaultIndex == 0)
        #expect(alert.cancelIndex == 0)
    }

    @Test func leavingASiteIsTheFirstAnswerAndCancelTheSecond() {
        let leave = PageDialog.actions(accept: "Leave", cancel: "Cancel")
        #expect(leave.buttons.map(\.title) == ["Leave", "Cancel"])
        #expect(leave.rows == [[1, 0]])
        #expect(leave.key(at: 0) == "↩")
        #expect(leave.key(at: 1) == "esc")
    }

    @Test func aPageDialogShowsItsSitesLetter() {
        #expect(PageDialog.site(in: "journal.example.com says") == "journal.example.com")
        #expect(PageDialog.site(in: "http://127.0.0.1:8000") == "127.0.0.1:8000")
        #expect(PageDialog.site(in: "localhost:3000 says") == "localhost:3000")
        #expect(PageDialog.site(in: "This page says") == nil)
        #expect(PageDialog.site(in: "Leave site?") == nil)
    }

    @Test func theCardNarrowsToFitASplitPane() {
        #expect(PageDialog.width(usual: 387, pageWidth: 1000) == 387)
        #expect(PageDialog.width(usual: 387, pageWidth: 380) == 356)
        #expect(PageDialog.width(usual: 387, pageWidth: 200) == 280)
    }
}
