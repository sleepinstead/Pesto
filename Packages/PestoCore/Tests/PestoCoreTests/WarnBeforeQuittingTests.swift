import Foundation
import Testing
@testable import PestoCore

/// Arc's General ▸ "Warn before quitting" is on by default: ⌘Q asks "Quit Pesto?" first, so a ⌘Q meant as ⌘W doesn't
/// close the browser (bug-1999). Pesto had it off, as Dia does.
@Suite struct WarnBeforeQuittingTests {
    private func load(_ json: String) throws -> AppSettings {
        try ModelFixtureTests.decoder.decode(AppSettings.self, from: Data(json.utf8))
    }

    /// On for new settings, for ones saved before the key existed, and for ones that saved it off while it was off by
    /// default (no mark), which turn it on once. A file saved after that keeps what it says, so "Quit, and don't ask
    /// again" stays off, and settings from another Mac never undo this Mac's mark.
    @Test(.bug(id: "bug-1999"))
    func theSettingIsOnByDefault() throws {
        #expect(AppSettings().warnBeforeQuitting && AppSettings().warnBeforeQuittingDefaultMigrated)
        #expect(try load("{}").warnBeforeQuitting)
        #expect(try load(#"{"warnBeforeQuitting": false}"#).warnBeforeQuitting)
        #expect(try !load(#"{"warnBeforeQuitting": false, "warnBeforeQuittingDefaultMigrated": true}"#).warnBeforeQuitting)
        var off = AppSettings()
        off.warnBeforeQuitting = false
        let saved = try ModelFixtureTests.decoder.decode(AppSettings.self, from: ModelFixtureTests.encoder.encode(off))
        #expect(!saved.warnBeforeQuitting)
        #expect(saved.warnBeforeQuittingDefaultMigrated)
        var unmarked = AppSettings()
        unmarked.warnBeforeQuittingDefaultMigrated = false
        #expect(AppSettings().applyingSynced(unmarked).warnBeforeQuittingDefaultMigrated)
    }

    /// "Quit Pesto?" guards the quit pressed by mistake, ⌘Q or Pesto ▸ Quit. A quit Apple Event (logout, restart, the Dock's
    /// Quit, a script, a newer copy replacing this one) and the menu bar item's Quit go through without it; a running
    /// download still asks on every one of them but a restart.
    @Test(.bug(id: "bug-1999"))
    func onlyCommandQAsks() {
        #expect(QuitPrompt.on(source: .appMenu, downloadsRunning: false, warnBeforeQuitting: true) == .confirmQuit)
        #expect(QuitPrompt.on(source: .appleEvent, downloadsRunning: false, warnBeforeQuitting: true) == .none)
        #expect(QuitPrompt.on(source: .menuBarItem, downloadsRunning: false, warnBeforeQuitting: true) == .none)
        #expect(QuitPrompt.on(source: .relaunch, downloadsRunning: false, warnBeforeQuitting: true) == .none)
        #expect(QuitPrompt.on(source: .appMenu, downloadsRunning: false, warnBeforeQuitting: false) == .none)
        for source: MenuBarMode.QuitSource in [.appMenu, .appleEvent, .menuBarItem] {
            #expect(QuitPrompt.on(source: source, downloadsRunning: true, warnBeforeQuitting: true) == .downloadsInProgress)
        }
        #expect(QuitPrompt.on(source: .appMenu, downloadsRunning: false, warnBeforeQuitting: AppSettings().warnBeforeQuitting) == .confirmQuit)
    }

    /// As in Arc, ⌘Q again while "Quit Pesto?" shows quits: the question takes it as Quit. Pesto ignored it, the Quit menu
    /// item being off while the question runs. ⇧⌘Q and ⌥⌘Q don't answer it, and "Downloads in progress" keeps waiting.
    @Test func commandQAgainAnswersQuit() {
        let command = KeyChord.Modifiers.command.rawValue
        let any: (String) -> Bool = { _ in true }
        let key = try! #require(QuitPrompt.confirmQuit.quitKey)
        #expect(key.match(.init(characters: "q", keyCode: 12, modifiers: command), typable: any) != nil)
        #expect(key.match(.init(characters: "q", keyCode: 12, modifiers: command | KeyChord.Modifiers.shift.rawValue), typable: any) == nil)
        #expect(key.match(.init(characters: "q", keyCode: 12, modifiers: command | KeyChord.Modifiers.option.rawValue), typable: any) == nil)
        #expect(key.match(.init(characters: "w", keyCode: 13, modifiers: command), typable: any) == nil)
        #expect(QuitPrompt.downloadsInProgress.quitKey == nil)
        #expect(QuitPrompt.none.quitKey == nil)
    }

    @Test func theQuestionSaysHowManyTabsWait() {
        #expect(QuitPrompt.message(tabs: 0) == "")
        #expect(QuitPrompt.message(tabs: 1) == "Your tab will be here when you’re back.")
        #expect(QuitPrompt.message(tabs: 24) == "Your 24 tabs will be here when you’re back.")
    }
}
