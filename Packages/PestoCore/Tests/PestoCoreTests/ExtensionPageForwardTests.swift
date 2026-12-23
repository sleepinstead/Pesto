import Foundation
import PestoCore
import Testing

/// A page an extension opens by itself stays out of sight when it belongs to another space's profile (bug-1792).
struct ExtensionPageForwardTests {
    let work = UUID(), hobbies = UUID(), tab = UUID()

    /// Browsec's sale page, from the profile of a space the window isn't on: it waits there. Pesto switched to that space.
    @Test(.bug(id: "bug-1792"))
    func anUnaskedPageForAnotherSpaceStaysBehind() {
        #expect(!ExtensionPagePlacement.comesForward(.create(inSpace: hobbies), focused: work, spaceOfTab: { _ in nil }, askedByPesto: false))
        #expect(!ExtensionPagePlacement.comesForward(.select(tab: tab), focused: work, spaceOfTab: { _ in self.hobbies }, askedByPesto: false))
    }

    /// From the space in front (a toolbar button, a page's own extension), it opens as in Chrome.
    @Test(.bug(id: "bug-1792"))
    func anUnaskedPageForThisSpaceComesForward() {
        #expect(ExtensionPagePlacement.comesForward(.create(inSpace: work), focused: work, spaceOfTab: { _ in nil }, askedByPesto: false))
        #expect(ExtensionPagePlacement.comesForward(.select(tab: tab), focused: work, spaceOfTab: { _ in self.work }, askedByPesto: false))
    }

    /// What Pesto opens itself (an options page from Settings ▸ Extensions) goes to its space, as before (bug-107).
    @Test(.bug(id: "bug-1792"))
    func whatPestoOpensAlwaysComesForward() {
        #expect(ExtensionPagePlacement.comesForward(.create(inSpace: hobbies), focused: work, spaceOfTab: { _ in nil }, askedByPesto: true))
    }
}
