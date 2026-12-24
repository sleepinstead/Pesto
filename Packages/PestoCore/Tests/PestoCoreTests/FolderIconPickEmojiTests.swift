@testable import PestoCore
import Foundation
import Testing

/// A folder's icon as an older Pesto saved it (bug-915): an emoji, and Replace Folder. They stay in the file and in sync, and
/// the folder is drawn as in Arc.
struct FolderIconPickEmojiTests {
    @Test func anEmojiHasAPickerIDOfItsOwn() {
        #expect(FolderIconPick.emoji("🍕").pickerID == "emoji:🍕")
        #expect(FolderIconPick(pickerID: "emoji:🍕") == .emoji("🍕"))
        #expect(FolderIconPick(pickerID: "emoji:") == nil)
        // An SF Symbol and Arc's glyph keep theirs.
        #expect(FolderIconPick(pickerID: "folder:star") == .arc(.star))
        #expect(FolderIconPick(pickerID: "star") == .system("star"))
    }

    @Test func anEmojiClearsTheSymbolsAndASymbolClearsTheEmoji() {
        var folder = SidebarItem.folder("Food", parent: nil)
        folder.folderIconPick = .system("fork.knife")
        folder.folderIconPick = .emoji("🍕")
        #expect(folder.folderEmoji == "🍕" && folder.folderSymbol == nil && folder.folderSystemSymbol == nil)
        #expect(folder.folderIconPick == .emoji("🍕"))
        folder.folderIconPick = .arc(.cutlery)
        #expect(folder.folderEmoji == nil && folder.folderSymbol == .cutlery)
        folder.folderIconPick = .emoji("🍕")
        folder.folderIconPick = nil
        #expect(folder.folderEmoji == nil && folder.folderSymbol == nil && folder.folderSystemSymbol == nil)
    }

    /// Only a Pesto with the switch writes the emoji, and it clears the symbols as it does: a folder with both was edited by
    /// hand or merged, and the emoji is the newest pick.
    @Test func anEmojiWinsOverASymbol() {
        var folder = SidebarItem.folder("Both", parent: nil)
        folder.folderSystemSymbol = "leaf.fill"
        folder.folderSymbol = .star
        folder.folderEmoji = "🌿"
        #expect(folder.folderIconPick == .emoji("🌿"))
    }

    /// Keys of their own, written only when set, so a Pesto from before them reads the folder as one with no icon.
    @Test func theEmojiAndReplaceAreSavedUnderKeysOfTheirOwn() throws {
        var folder = SidebarItem.folder("Food", parent: nil)
        folder.folderIconPick = .emoji("🍕")
        folder.folderIconReplaces = true
        let data = try JSONEncoder().encode(folder)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        #expect(json?["folderEmoji"] as? String == "🍕")
        #expect(json?["folderIconReplaces"] as? Bool == true)
        #expect(json?["folderSymbol"] == nil && json?["folderSystemSymbol"] == nil)
        let reloaded = try JSONDecoder().decode(SidebarItem.self, from: data)
        #expect(reloaded == folder)

        let plain = try JSONSerialization.jsonObject(with: JSONEncoder().encode(SidebarItem.folder("Plain", parent: nil))) as? [String: Any]
        #expect(plain?["folderEmoji"] == nil && plain?["folderIconReplaces"] == nil)
    }

    @Test func mergeKeepsAReplaceChosenOnThisMac() throws {
        var base = SidebarItem.folder("Food", parent: nil)
        base.folderIconPick = .emoji("🍕")
        var local = base, remote = base
        local.folderIconReplaces = true
        remote.title = "Dinner"
        let merged = try #require(SidebarMerge.mergeItem(base: base, local: local, remote: remote))
        #expect(merged.folderIconReplaces == true)
        #expect(merged.folderIconPick == .emoji("🍕"))
        #expect(merged.title == "Dinner")
    }

    @Test func aSavedEmojiIsNotDrawn() {
        var folder = SidebarItem.folder("Food", parent: nil)
        folder.folderIconPick = .emoji("🍕")
        folder.folderIconReplaces = true
        #expect(folder.drawnFolderIconPick == nil)
        folder.folderIconPick = .system("fork.knife")
        #expect(folder.drawnFolderIconPick == .system("fork.knife"))
    }
}
