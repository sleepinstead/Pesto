import CoreGraphics
import PestoCore
import Testing

struct DialogPlacementTests {
    let window = CGSize(width: 1280, height: 800)
    let page = CGRect(x: 270, y: 8, width: 1002, height: 784)

    @Test func standsOverTheMiddleOfThePage() {
        let line = DialogPlacement.line(for: CGSize(width: 400, height: 150), page: page, window: window)
        #expect(line == CGRect(x: 571, y: 475, width: 400, height: 0))
    }

    @Test func aTallOneStaysInTheWindow() {
        let tall = DialogPlacement.line(for: CGSize(width: 400, height: 600), page: page, window: window)
        #expect(tall.maxY == 700)
        let taller = DialogPlacement.line(for: CGSize(width: 400, height: 900), page: page, window: window)
        #expect(taller.maxY == 792)
    }

    /// A narrow split at the window's edge, and a window narrower than the dialog.
    @Test func doesNotHangOffTheSide() {
        let edge = CGRect(x: 1000, y: 0, width: 280, height: 800)
        #expect(DialogPlacement.line(for: CGSize(width: 400, height: 150), page: edge, window: window).maxX == 1272)
        let narrow = CGSize(width: 300, height: 500)
        #expect(DialogPlacement.line(for: CGSize(width: 400, height: 150), page: CGRect(origin: .zero, size: narrow), window: narrow).midX == 150)
    }
}
