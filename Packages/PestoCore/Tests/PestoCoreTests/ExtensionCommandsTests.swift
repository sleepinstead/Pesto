import PestoCore
import Testing

/// Extension keyboard shortcuts outside Global scope (bug-701): Chromium keeps them per profile in
/// extensions.commands, and Pesto runs the ones that open the extension's popup.
struct ExtensionCommandsTests {
    static let option = KeyChord.Modifiers.option.rawValue
    static let shift = KeyChord.Modifiers.shift.rawValue
    static let command = KeyChord.Modifiers.command.rawValue
    static let control = KeyChord.Modifiers.control.rawValue
    static let pref = #"{"mac:Alt+Shift+Y":{"command_name":"_execute_action","extension":"miocmppoaodadgmokcmlndeobefobgfb","global":false},"mac:Command+Shift+L":{"command_name":"lock","extension":"aeblfdkhhhdcdjpifhhbdiojplfjncoa","global":false},"mac:MacCtrl+Period":{"command_name":"_execute_browser_action","extension":"x","global":true},"linux:Ctrl+K":{"command_name":"_execute_action","extension":"y","global":false}}"#

    @Test(.bug(id: "bug-701"))
    func readsTheMacBindingsChromiumKeeps() {
        let b = ExtensionCommands.bindings(prefJSON: Self.pref)
        #expect(b.count == 3)
        let popup = b.first { $0.extensionID == "miocmppoaodadgmokcmlndeobefobgfb" }
        #expect(popup?.key == "Y" && popup?.modifiers == [.option, .shift] && popup?.global == false)
        #expect(b.first { $0.command == "lock" }?.modifiers == [.command, .shift])
        #expect(b.first { $0.extensionID == "x" }?.key == "Period" && b.first { $0.extensionID == "x" }?.modifiers == [.control])
        #expect(ExtensionCommands.bindings(prefJSON: "nonsense").isEmpty)
    }

    @Test(.bug(id: "bug-701"))
    func aKeyPressFindsItsShortcut() {
        let b = ExtensionCommands.bindings(prefJSON: Self.pref)
        // ⌥⇧Y: the popup's shortcut, whatever case the letter comes in.
        #expect(ExtensionCommands.binding(in: b, characters: "Y", keyCode: 16, modifiers: Self.option | Self.shift)?.command == "_execute_action")
        #expect(ExtensionCommands.binding(in: b, characters: "y", keyCode: 16, modifiers: Self.option | Self.shift)?.command == "_execute_action")
        // Other modifiers, or the letter alone: not it.
        #expect(ExtensionCommands.binding(in: b, characters: "Y", keyCode: 16, modifiers: Self.option) == nil)
        #expect(ExtensionCommands.binding(in: b, characters: "Y", keyCode: 16, modifiers: 0) == nil)
        // A Global one is the system's: macOS runs it as a hot key, so Pesto leaves it alone.
        #expect(ExtensionCommands.binding(in: b, characters: ".", keyCode: 47, modifiers: Self.control) == nil)
    }

    @Test(arguments: [
        ("Ctrl+Shift+Comma", "<", 43, control, command),
        ("Ctrl+Shift+Period", ">", 47, control, command),
        ("Command+Shift+Comma", "<", 43, command, control),
        ("MacCtrl+Shift+Period", ">", 47, control, command),
    ])
    func storedMacShortcutsDistinguishControlAndCommand(
        accelerator: String, characters: String, keyCode: UInt16, matchingModifier: UInt, otherModifier: UInt
    ) {
        let pref = """
            {"mac:\(accelerator)":{"command_name":"example-command","extension":"abcdefghijklmnopabcdefghijklmnop","global":false}}
            """
        let bindings = ExtensionCommands.bindings(prefJSON: pref)
        let matching = ExtensionCommands.binding(in: bindings, characters: characters, keyCode: keyCode,
                                                 modifiers: matchingModifier | Self.shift)
        let other = ExtensionCommands.binding(in: bindings, characters: characters, keyCode: keyCode,
                                              modifiers: otherModifier | Self.shift)
        #expect(matching?.command == "example-command")
        #expect(other == nil)
    }

    @Test(.bug(id: "bug-701"))
    func theActionCommandsOpenThePopup() {
        #expect(ExtensionCommands.opensPopup("_execute_action"))
        #expect(ExtensionCommands.opensPopup("_execute_browser_action"))
        #expect(ExtensionCommands.opensPopup("_execute_page_action"))
        #expect(!ExtensionCommands.opensPopup("lock"))
    }

    /// Obsidian Web Clipper's ⌘⇧O is Pesto's Show Little Window "Open In" Menu too, dimmed in a browser window: the key
    /// goes to the extension there, as in Arc. Where Pesto's row runs, or is hidden but its key still acts, Pesto keeps it.
    @Test(.bug(id: "bug-744"))
    func anExtensionGetsAKeyWhosePestoRowIsDimmed() {
        #expect(ExtensionCommands.extensionTakes(pestoMenuRanIt: false, pestoRowHidden: false))
        #expect(!ExtensionCommands.extensionTakes(pestoMenuRanIt: true, pestoRowHidden: false))
        #expect(!ExtensionCommands.extensionTakes(pestoMenuRanIt: false, pestoRowHidden: true))
    }

    /// A ⌘ key typed in a page reaches Pesto before the page only through the engine's key hook: there an extension's
    /// shortcut comes first, as in Chrome and Arc. ⌘⇧Y, which Pesto has no command for, and the clipper's ⌘⇧O, whose Pesto
    /// row is dimmed in a browser window, are the extension's; a Pesto row that runs, or a hidden one whose key still
    /// acts, keeps its key.
    @Test(.bug(id: "bug-744"))
    func anExtensionsKeyComesBeforeThePage() {
        #expect(ExtensionCommands.extensionTakesBeforePage(pestoRowCanRun: nil, pestoRowHidden: false))
        #expect(ExtensionCommands.extensionTakesBeforePage(pestoRowCanRun: false, pestoRowHidden: false))
        #expect(!ExtensionCommands.extensionTakesBeforePage(pestoRowCanRun: true, pestoRowHidden: false))
        #expect(!ExtensionCommands.extensionTakesBeforePage(pestoRowCanRun: false, pestoRowHidden: true))
    }
}
