import PestoCore
import Foundation
import Testing

/// Where a Little Window's page goes when it is sent to a space (bug-92).
struct SpaceWindowTests {
    let a = UUID(), b = UUID(), c = UUID()
    let home = UUID(), personal = UUID(), work = UUID()

    /// Arc: window A shows Work and was used last, window B shows Personal; Personal goes to B.
    @Test(.bug(id: "bug-92"))
    func aWindowShowingTheSpaceTakesThePage() {
        #expect(SpaceWindow.window(for: personal, windows: [(a, home), (b, personal)], lastUsed: a) == b)
        #expect(SpaceWindow.window(for: home, windows: [(a, home), (b, personal)], lastUsed: a) == a)
    }

    @Test(.bug(id: "bug-92"))
    func otherwiseTheWindowInUseLastSwitches() {
        #expect(SpaceWindow.window(for: work, windows: [(b, personal), (a, home)], lastUsed: a) == a)
        // The window in use can be hidden (the last one closed), so not in the list.
        #expect(SpaceWindow.window(for: work, windows: [], lastUsed: a) == a)
    }

    /// Of several windows on the space, the one in use last, else the frontmost.
    @Test(.bug(id: "bug-92"))
    func severalWindowsOnTheSpace() {
        #expect(SpaceWindow.window(for: personal, windows: [(b, personal), (c, personal), (a, home)], lastUsed: c) == c)
        #expect(SpaceWindow.window(for: personal, windows: [(c, personal), (b, personal), (a, home)], lastUsed: a) == c)
    }
}
