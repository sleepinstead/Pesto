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
        #expect(leave.leadingOrder == [1])
        #expect(leave.key(at: 0) == "↩")
        #expect(leave.key(at: 1) == "ESC")
    }

    @Test func theCardNarrowsToFitASplitPane() {
        #expect(PageDialog.width(usual: 387, pageWidth: 1000) == 387)
        #expect(PageDialog.width(usual: 387, pageWidth: 380) == 356)
        #expect(PageDialog.width(usual: 387, pageWidth: 200) == 280)
    }
}
