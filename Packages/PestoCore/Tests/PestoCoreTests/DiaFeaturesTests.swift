import PestoCore
import Foundation
import Testing

/// Notes (Dia 1.62): a tab of text that stays on this Mac.
struct NoteTests {
    /// In a split, a note's row showed the grey square of a site without an icon.
    @Test func aNoteAndAnEaselHaveTheirIconsEverywhere() {
        let note = TabData(url: Note().url)
        #expect(note.iconKey.flatMap(NativeAddress.symbol(iconKey:)) == "note.text")
        #expect(note.iconKey.map(TabCustomIcon.followsTheme(key:)) == true, "light on a dark space")
        #expect(NativeAddress.symbol(for: "https://example.com/") == nil && NativeAddress.iconKey(for: "https://example.com/") == nil)
        #expect(NativeAddress.symbol(iconKey: "custom-symbol-1234") == nil, "a picked symbol is a file")
    }

    @Test func theTextKeepsItsMargins() {
        #expect(Note.sideMargin(pageWidth: 1096, scale: 1) == 208)
        #expect(Note.sideMargin(pageWidth: 545, scale: 1) == 32)
        #expect(Note.sideMargin(pageWidth: 1096, scale: 1.5) == 38)
    }

    @Test func theAddressNamesTheNote() {
        let note = Note()
        #expect(note.url == "note://\(note.id.uuidString)")
        #expect(Note.id(fromURL: note.url) == note.id)
        #expect(Note.id(fromURL: "note://nonsense") == nil)
        #expect(Note.id(fromURL: Easel().url) == nil && Easel.id(fromURL: note.url) == nil)
        #expect(NativeAddress.isNative(note.url) && NativeAddress.isNative(Easel().url))
        #expect(!NativeAddress.isNative("https://example.com"))
    }

    @Test func theFirstLineWithTextIsTheTitle() {
        #expect(Note.title(of: "") == "New Note")
        #expect(Note.title(of: " \n\t\n") == "New Note")
        #expect(Note.title(of: "\n  Groceries \nMilk") == "Groceries")
        let long = Note.title(of: String(repeating: "a", count: 200))
        #expect(long.count == 81 && long.hasSuffix("…"))
        #expect(Note(text: " \n").isBlank && !Note(text: "a").isBlank)
    }

    @Test func aFileMissingFieldsStillOpens() throws {
        let id = UUID()
        let note = try JSONDecoder().decode(Note.self, from: Data(#"{"id":"\#(id.uuidString)"}"#.utf8))
        #expect(note.id == id && note.text.isEmpty)
        let full = Note(id: id, text: "Hi 👋", edited: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(try JSONDecoder().decode(Note.self, from: JSONEncoder().encode(full)) == full)
    }

    @Test func findCountsAndGoesRound() {
        let text = "Cat 👋 cat CAT café"
        let any = Note.matches(of: "cat", in: text, matchCase: false)
        #expect(any.count == 3 && Note.matches(of: "cat", in: text, matchCase: true).count == 1)
        #expect(any.map { (text as NSString).substring(with: $0) } == ["Cat", "cat", "CAT"])
        #expect(Note.matches(of: "cafe", in: text, matchCase: false).count == 1)
        #expect(Note.matches(of: "", in: text, matchCase: false).isEmpty)
        #expect(Note.nextMatch(from: nil, forward: true, among: any, caret: 5) == 1, "from the caret on")
        #expect(Note.nextMatch(from: nil, forward: true, among: any, caret: 99) == 0)
        #expect(Note.nextMatch(from: 2, forward: true, among: any, caret: 0) == 0)
        #expect(Note.nextMatch(from: 0, forward: false, among: any, caret: 0) == 2)
        #expect(Note.nextMatch(from: 0, forward: true, among: [], caret: 0) == nil)
    }

    @Test func aGroupThatStartsWithANoteShowsItsGlyph() {
        let id = UUID()
        var tab = TabData(url: Note().url)
        #expect(GroupIcon.row(id, tab) == .note(id))
        tab.customIconKey = "emoji:📝"
        #expect(GroupIcon.row(id, tab) != .note(id))
        #expect(GroupIcon.note(id).commandBar.symbol == "note.text")
    }
}

/// Focus Mode: the page alone, the window's own choices untouched.
struct FocusModeTests {
    @Test func itHidesTheSidebarWithoutChangingTheChoice() {
        #expect(FocusMode.showsSidebar(chosen: true, focused: false))
        #expect(!FocusMode.showsSidebar(chosen: true, focused: true))
        #expect(!FocusMode.showsSidebar(chosen: false, focused: false), "leaving it doesn't bring out a sidebar that was hidden")
    }

    @Test func theToolbarFloatsWhileItIsOn() {
        var s = AppSettings()
        #expect(!s.hidesToolbar(above: "https://example.com"))
        #expect(s.hidesToolbar(above: "https://example.com", focusMode: true))
        s.showToolbar = false
        #expect(!s.hidesToolbar(above: "https://example.com", focusMode: true), "no toolbar to float")
    }

    @Test func theMenuRowSaysWhatItDoes() {
        #expect(FocusMode.menuTitle(focused: false) == "Enter Focus Mode")
        #expect(FocusMode.menuTitle(focused: true) == "Exit Focus Mode")
    }
}

/// Dia 1.61's shortest "Archive tabs after".
struct EightHourArchiveTests {
    @Test func itIsOfferedFirstAndSurvivesASave() throws {
        #expect(AutoArchiveThreshold.allCases.first == .eightHours)
        #expect(AutoArchiveThreshold.eightHours.seconds == 8 * 3600 && AutoArchiveThreshold.eightHours.label == "8 hours")
        var s = AppSettings()
        #expect(s.autoArchive == .twelveHours, "the default stays")
        s.autoArchive = .eightHours
        let back = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        #expect(back.autoArchive == .eightHours)
    }
}

struct SettingsWithoutRemovedFeaturesTests {
    @Test func noSettingIsListedTwice() {
        let places = SettingsCatalog.entries.map { "\($0.page.path) \($0.section) \($0.title)" }
        #expect(Set(places).count == places.count, "\(Dictionary(grouping: places) { $0 }.filter { $0.value.count > 1 }.keys)")
    }

    @Test func nothingPointsAtARemovedFeature() {
        for word in ["iCloud", "App icon", "anonymous", "crash report", "automatic update", "Share Pesto"] {
            #expect(!SettingsCatalog.entries.contains { $0.title.localizedCaseInsensitiveContains(word) }, "\(word)")
        }
    }
}
