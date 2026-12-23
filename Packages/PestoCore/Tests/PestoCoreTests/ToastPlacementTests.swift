import CoreGraphics
import PestoCore
import Testing

/// Pesto's toast at the bottom right of the window.
struct ToastPlacementTests {
    let toast = CGSize(width: 270, height: 44)
    let window = CGRect(x: 0, y: 0, width: 1280, height: 800)

    @Test func restsAtTheWindowsBottomRight() {
        // The sidebar on the left, the page's card 10 pt in from the window's edges.
        let page = CGRect(x: 328, y: 10, width: 942, height: 780)
        #expect(ToastPlacement.frame(size: toast, page: page, window: window) == CGRect(x: 990, y: 20, width: 270, height: 44))
        // The page runs past the window's edge beside a side panel: the toast stays inside.
        let past = CGRect(x: 417, y: 10, width: 942, height: 780)
        #expect(ToastPlacement.frame(size: toast, page: past, window: window).maxX == 1260)
    }

    @Test func leavesASidebarAtTheRightAlone() {
        let page = CGRect(x: 10, y: 10, width: 942, height: 780)
        #expect(ToastPlacement.frame(size: toast, page: page, window: window) == CGRect(x: 662, y: 20, width: 270, height: 44))
    }

    /// It starts a whole toast below the window's edge, so nothing of it shows before it rises.
    @Test func startsBelowTheWindow() {
        #expect(ToastPlacement.travel > ToastPlacement.inset + ToastLayout.height)
    }

    @Test(arguments: [(1280.0, 1270.0, 520.0), (640, 630, 520), (480, 480, 440), (300, 300, 260), (640, 312, 272)])
    func isNeverWiderThanTheWindowLeavesRoomFor(windowWidth: CGFloat, pageRight: CGFloat, limit: CGFloat) {
        let window = CGRect(x: 0, y: 0, width: windowWidth, height: 420)
        let page = CGRect(x: 10, y: 10, width: pageRight - 10, height: 400)
        #expect(ToastPlacement.limit(page: page, window: window) == limit)
        let widest = ToastPlacement.frame(size: CGSize(width: limit, height: 44), page: page, window: window)
        #expect(widest.minX >= 20 && window.contains(widest))
    }
}

struct ToastLayoutTests {
    @Test func wordsAlone() {
        let row = ToastLayout(text: 100)
        #expect(ToastLayout.tileFrame == CGRect(x: 8, y: 8, width: 28, height: 28))
        #expect(row.text == CGRect(x: 46, y: 13, width: 100, height: 18))
        #expect(row.width == 162)
        #expect(row.buttons.isEmpty && row.cap == .zero && row.chevron == .zero)
    }

    @Test func buttonsEndAsFarInAsTheyStandFromTheTop() {
        let row = ToastLayout(text: 100, buttons: [60, 28])
        #expect(row.buttons == [CGRect(x: 160, y: 8, width: 60, height: 28), CGRect(x: 224, y: 8, width: 28, height: 28)])
        #expect(row.width == 260)
    }

    @Test func aChevronSaysTheWholeToastOpens() {
        let row = ToastLayout(text: 100, opens: true)
        #expect(row.chevron == CGRect(x: 152, y: 14, width: 16, height: 16))
        #expect(row.width == 178)
    }

    /// "[esc] again to exit full screen": the cap stands where the words would start.
    @Test func aCapStartsTheRowWhenNothingIsBeforeIt() {
        let row = ToastLayout(text: 0, cap: 34, after: 150)
        #expect(row.text == .zero)
        #expect(row.cap == CGRect(x: 46, y: 10, width: 34, height: 24))
        #expect(row.after.minX == 90)
    }

    @Test func theCutComesOffTheLastWordsFirst() {
        let whole = ToastLayout(text: 80, cap: 34, after: 200)
        let some = ToastLayout(text: 80, cap: 34, after: 200, limit: whole.width - 50)
        #expect(some.text.width == 80 && some.after.width == 150 && some.width == whole.width - 50)
        let words = ToastLayout(text: 600, buttons: [60], limit: 300)
        #expect(words.width == 300)
        #expect(words.text.maxX <= words.buttons[0].minX && words.buttons[0].maxX == 292)
    }
}
