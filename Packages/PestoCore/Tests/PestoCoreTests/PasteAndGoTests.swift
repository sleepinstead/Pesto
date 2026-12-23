import PestoCore
import Testing

/// ⌥⌘V opens the clipboard as a new tab, or pastes while you type (bug-610).
struct PasteAndGoTests {
    @Test(.bug(id: "bug-610"))
    func opensTheClipboardUnlessTyping() {
        #expect(PasteAndGo.outcome(typing: false, clipboard: "https://example.com/a") == .open("https://example.com/a"))
        #expect(PasteAndGo.outcome(typing: false, clipboard: "  best pizza\n in town ") == .open("best pizza in town"))
        #expect(PasteAndGo.outcome(typing: true, clipboard: "https://example.com/a") == .paste, "a text field just pastes")
        #expect(PasteAndGo.outcome(typing: true, clipboard: nil) == .paste)
        #expect(PasteAndGo.outcome(typing: false, clipboard: nil) == .nothing)
        #expect(PasteAndGo.outcome(typing: false, clipboard: " \n\t") == .nothing)
        #expect(PasteAndGo.outcome(typing: false, clipboard: String(repeating: "a", count: 2049)) == .nothing)
        // Pesto takes the press before the page: a page that has the keys never hands an unused ⌥⌘V back
        // (real keys, 20 Nov 2026; the tests).
        #expect(ShortcutPriority.defaultPriority(for: "pasteAndGo") == .preferPesto)
    }

    /// A page's own text field gets ⌥⌘V first, as in Chrome: Google Sheets' Paste format only is ⌥⌘V, and Pesto took
    /// the key before the page and pasted the whole cell (bug-1217). A page that leaves the key hands it back, and Pesto
    /// pastes there. Pesto's own fields and a page without a field keep Paste and Go first.
    @Test(.bug(id: "bug-1217"))
    func aPagesTextFieldGetsTheKeyFirst() {
        #expect(!PasteAndGo.takesBeforePage(.preferPesto, pageFieldHasKeys: true))
        #expect(PasteAndGo.takesBeforePage(.preferPesto, pageFieldHasKeys: false))
        // The other choices in Settings ▸ Shortcuts give the page the first press anyway.
        for priority in [ShortcutPriority.useBoth, .preferWebsites] {
            #expect(!PasteAndGo.takesBeforePage(priority, pageFieldHasKeys: true))
            #expect(!PasteAndGo.takesBeforePage(priority, pageFieldHasKeys: false))
        }
    }

    @Test func theRowSaysWhetherItOpensOrSearches() {
        #expect(PasteAndGo.title(isAddress: true) == "Paste and Go" && PasteAndGo.title(isAddress: nil) == "Paste and Go")
        #expect(PasteAndGo.title(isAddress: false) == "Paste and Search")
    }
}
