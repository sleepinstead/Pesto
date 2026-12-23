import Testing
@testable import PestoCore

/// A second click on a menu's button closes the menu and leaves it closed.
struct MenuPressTests {
    /// Opened by a click at 1, closed by the next one's mouse-down at 5.
    private func closedBySecondClick(seen: Bool) -> MenuPress {
        var p = MenuPress()
        p.pressed(at: 1)
        if seen { p.pressed(at: 5) }
        p.closed("new", at: 5.01)
        return p
    }

    @Test(arguments: [true, false])
    func theClickThatClosesAMenuDoesNotOpenIt(seen: Bool) {
        #expect(closedBySecondClick(seen: seen).staysClosed("new", byClick: true))
    }

    @Test func theNextClickOpensIt() {
        var p = closedBySecondClick(seen: false)
        p.pressed(at: 5.2)
        #expect(!p.staysClosed("new", byClick: true))
    }

    @Test func anotherMenusButtonOpensItsOwn() {
        #expect(!closedBySecondClick(seen: true).staysClosed("downloads", byClick: true))
    }

    @Test func aShortcutAlwaysOpensIt() {
        #expect(!closedBySecondClick(seen: true).staysClosed("new", byClick: false))
    }

    @Test func aMenuThatNeverClosedOpens() {
        var p = MenuPress()
        #expect(!p.staysClosed("new", byClick: true))
        p.pressed(at: 1)
        #expect(!p.staysClosed("new", byClick: true))
    }
}
