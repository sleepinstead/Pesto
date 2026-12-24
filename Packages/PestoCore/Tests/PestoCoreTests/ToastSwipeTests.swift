import CoreGraphics
import PestoCore
import Testing

struct ToastSwipeTests {
    @Test func fingersUpSendItAwayOnce() {
        var swipe = ToastSwipe()
        swipe.begin()
        let first = swipe.move(right: 0, up: 10)
        let second = swipe.move(right: 2, up: 6)
        let third = swipe.move(right: 0, up: 20)
        #expect([first, second, third] == [false, true, false])
    }

    @Test func toTheRightEdgeToo() {
        var swipe = ToastSwipe()
        swipe.begin()
        let right = swipe.move(right: 16, up: -3)
        #expect(right)
    }

    @Test func downLeftAndScrollsFromElsewhereLeaveIt() {
        var swipe = ToastSwipe()
        let elsewhere = swipe.move(right: 0, up: 50)
        swipe.begin()
        let down = swipe.move(right: 0, up: -50)
        swipe.begin()
        let left = swipe.move(right: -40, up: 20)
        swipe.begin()
        swipe.end()
        let momentum = swipe.move(right: 0, up: 50)
        #expect([elsewhere, down, left, momentum] == [false, false, false, false])
    }

    /// Natural scrolling or not, fingers that go up go up.
    @Test func aScrollGivesTheFingersOwnWay() {
        #expect(ToastSwipe.fingers(dx: 1, dy: -5, inverted: true) == (1, 5))
        #expect(ToastSwipe.fingers(dx: -1, dy: 5, inverted: false) == (1, 5))
    }
}
