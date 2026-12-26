import CoreGraphics
import PestoCore
import Testing

/// Pesto's toast, in the middle of the page's top edge.
struct ToastPlacementTests {
    let toast = CGSize(width: 270, height: ToastLayout.height)
    let window = CGRect(x: 0, y: 0, width: 1280, height: 800)

    /// The sidebar on the left, a toolbar over the page: the toast lies half on each.
    @Test func restsHalfOverTheToolbar() {
        let page = CGRect(x: 328, y: 10, width: 942, height: 738)
        let rest = ToastPlacement.frame(size: toast, page: page, window: window)
        #expect(rest.midX == page.midX)
        #expect(rest.minY < page.maxY && rest.maxY > page.maxY)
        #expect(abs(rest.midY - page.maxY) <= 4)
    }

    /// With no toolbar it hangs from the window's edge, all of it in the window.
    @Test func hangsInThePageWithNoToolbar() {
        let whole = CGRect(x: 0, y: 0, width: 1280, height: 800)
        #expect(ToastPlacement.frame(size: toast, page: whole, window: window) == CGRect(x: 505, y: 752, width: 270, height: 38))
    }

    /// The page runs past the window's edge beside a side panel: the toast is in the middle of what shows.
    @Test func isInTheMiddleOfWhatShows() {
        let past = CGRect(x: 480, y: 10, width: 942, height: 738)
        #expect(ToastPlacement.frame(size: toast, page: past, window: window).midX == 880)
    }

    /// Under a toolbar that floats over the page.
    @Test func clearsAFloatingToolbar() {
        let page = CGRect(x: 10, y: 10, width: 942, height: 780)
        #expect(ToastPlacement.clear(page: page, toolbar: 42).maxY == 748)
        #expect(ToastPlacement.clear(page: CGRect(x: 0, y: 0, width: 300, height: 30), toolbar: 44).height == 0)
    }

    /// It starts a whole toast above the window's edge, so nothing of it shows before it drops.
    @Test func startsAboveTheWindow() {
        let rest = CGRect(x: 505, y: 733, width: 270, height: 38)
        #expect(rest.minY + ToastPlacement.travel(from: rest, window: window) > window.maxY)
    }

    @Test(arguments: [(1280.0, 1270.0, 520.0), (640, 630, 520), (480, 480, 450), (300, 300, 270), (640, 312, 282)])
    func isNeverWiderThanThePageLeavesRoomFor(windowWidth: CGFloat, pageRight: CGFloat, limit: CGFloat) {
        let window = CGRect(x: 0, y: 0, width: windowWidth, height: 420)
        let page = CGRect(x: 10, y: 10, width: pageRight - 10, height: 400)
        #expect(ToastPlacement.limit(page: page, window: window) == limit)
        let widest = ToastPlacement.frame(size: CGSize(width: limit, height: 38), page: page, window: window)
        #expect(widest.minX >= 10 && window.contains(widest))
    }
}

struct ToastLayoutTests {
    @Test func wordsAlone() {
        let row = ToastLayout(text: 100)
        #expect(ToastLayout.picture == CGRect(x: 0, y: 0, width: 38, height: 38))
        #expect(row.text == CGRect(x: 38, y: 10, width: 100, height: 18))
        #expect(row.width == 152)
        #expect(row.buttons.isEmpty && row.after == .zero && row.key == .zero)
    }

    /// "Press again to leave  esc  [Edit]": words, the quieter part, the key, the button.
    @Test func thePartsStandInOrder() {
        let row = ToastLayout(text: 100, after: 50, key: 20, buttons: [44, 26])
        #expect(row.after.minX == 143 && row.key.minX == 205)
        #expect(row.buttons == [CGRect(x: 237, y: 6, width: 44, height: 26), CGRect(x: 283, y: 6, width: 26, height: 26)])
        // As far in from the end as they stand from the top.
        #expect(row.width == 315)
    }

    @Test func theCutComesOffTheQuieterPartFirst() {
        let whole = ToastLayout(text: 80, after: 200, key: 34)
        let some = ToastLayout(text: 80, after: 200, key: 34, limit: whole.width - 50)
        #expect(some.text.width == 80 && some.after.width == 150 && some.width == whole.width - 50)
        let words = ToastLayout(text: 600, buttons: [60], limit: 300)
        #expect(words.width == 300)
        #expect(words.text.maxX <= words.buttons[0].minX && words.buttons[0].maxX == 294)
    }

    /// "110%  Reset" on its way to "100%" and back: the card's width glides, no part is narrower than it needs, and a button
    /// the last one didn't have is in its place.
    @Test func oneRowGlidesIntoAnother() {
        let zoomed = ToastLayout(text: 34, buttons: [55]), plain = ToastLayout(text: 36)
        #expect(plain.moving(from: zoomed, 0).width == zoomed.width && plain.moving(from: zoomed, 1) == plain)
        #expect(plain.moving(from: zoomed, 0.5).width == (plain.width + zoomed.width) / 2)
        #expect(zoomed.moving(from: plain, 0).buttons == zoomed.buttons)
        let wide = ToastLayout(text: 80, buttons: [55]), half = zoomed.moving(from: wide, 0.5)
        #expect(half.buttons[0].width == 55 && half.buttons[0].minX == (wide.buttons[0].minX + zoomed.buttons[0].minX) / 2 && half.text == zoomed.text)
    }
}
