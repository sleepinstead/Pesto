import Testing
@testable import PestoCore

@Suite struct NewItemMenuTests {
    private func rows(canSplit: Bool = true, incognito: Bool = false, cards: Bool = false) -> [NewItemMenu.Row] {
        NewItemMenu.groups(folder: cards ? "New Group" : "New Folder", cards: cards, canSplit: canSplit, incognito: incognito).flatMap { $0 }
    }

    @Test func aTabComesFirstAndEverythingItMakesIsThere() {
        #expect(rows().map(\.title) == ["New Tab", "New Split", "New Folder", "New Note", "New Space"])
        #expect(rows().map(\.action) == ["newTab", "addSplitView", "newFolder", "newNote", "newSpace"])
        #expect(rows().filter { !$0.enabled }.isEmpty)
        #expect(NewItemMenu.groups(folder: "", cards: false, canSplit: true, incognito: false).filter { $0.isEmpty }.isEmpty, "no line without rows on both sides")
    }

    /// With nothing to split, or in an incognito window (a note would be kept), the row stays, dimmed.
    @Test func whatCantRunIsDimmedNotMissing() {
        #expect(rows(canSplit: false).filter { !$0.enabled }.map(\.title) == ["New Split"])
        #expect(rows(incognito: true).filter { !$0.enabled }.map(\.title) == ["New Note"])
    }

    @Test func foldersOnCardsAreGroups() {
        #expect(rows(cards: true)[2] == .init(action: "newFolder", title: "New Group", symbol: "rectangle.stack", enabled: true))
    }

    @Test func aPlusIsWrittenAsAPlus() {
        #expect(NewItemMenu.shortcut("⌃⇧=") == "⌃+" && NewItemMenu.shortcut("⌃⇧E") == "⌃⇧E")
    }
}
