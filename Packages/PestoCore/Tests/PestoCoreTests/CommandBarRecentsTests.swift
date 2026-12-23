import Testing
@testable import PestoCore

/// 22 Dec 2026: the empty bar listed "Google" twice, both archived seconds before.
@Suite struct CommandBarRecentsTests {
    @Test func aPageArchivedTwiceIsListedOnce() {
        let archive = ["https://www.google.com/", "https://www.google.com/", "https://brave.com/", "https://example.org/"]
        #expect(CommandBarRecents.archived(archive, open: [], limit: 2) == [0, 2])
    }

    @Test func aPageThatIsOpenIsNotOfferedAgain() {
        #expect(CommandBarRecents.archived(["https://github.com/", "https://brave.com/"], open: ["https://github.com/"], limit: 2) == [1])
        #expect(CommandBarRecents.archived(["https://brave.com/"], open: [], limit: 0).isEmpty)
    }
}
