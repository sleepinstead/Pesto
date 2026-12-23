import PestoCore
import Testing

/// Archive ▸ View History (⌘Y) is Chromium's History page for the space's profile, as in Arc (bug-590).
/// Tests/Tests/view-history.test checks that the key binding opens it.
struct HistoryPageTests {
    @Test(.bug(id: "bug-590")) func isChromiumsHistoryNotTheArchive() {
        #expect(HistoryPage.url == "chrome://history")
        // The archive has its own row, View Archive…; typing "archive" finds that one.
        #expect(!HistoryPage.triggers.contains("archive"))
        #expect(!HistoryPage.triggers.contains("closed tabs"))
        #expect(HistoryPage.triggers.contains("history"))
    }

    @Test(.bug(id: "bug-590")) func keepsTheIDKeyBindingsSaved() {
        // keybindings.json stores overrides by id; renaming it would drop a shortcut someone set.
        #expect(HistoryPage.action == "viewArchive")
        // Arc's View History prefers websites (bug-2135).
        #expect(ShortcutPriority.defaultPriority(for: HistoryPage.action) == .preferWebsites)
    }
}
