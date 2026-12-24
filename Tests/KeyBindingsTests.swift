import AppKit

/// The command list KeyBindingRegistry keeps: the built-in actions and the user's shortcuts on them,
/// through every way the list is rebuilt.
@main
enum KeyBindingsTests {
    static var failures = 0
    static var checks = 0
    static func expect(_ condition: Bool, _ message: String) {
        checks += 1
        if !condition { failures += 1; print("FAIL: \(message)") }
    }

    @MainActor
    static func main() {
        recordedDeleteShortcuts()
        recordedShortcuts()
        let registry = KeyBindingRegistry.shared
        let builtIn = registry.actions.count
        let id = "newFolder", own = registry.action(id)?.shortcuts
        let chord = Shortcut("j", [.command, .option])
        registry.setShortcuts([chord], for: id)
        expect(registry.action(id)?.shortcuts == [chord], "a command takes a shortcut")

        // keybindings.json written by another Mac (settings sync): every command stays, with the shortcuts that file gives.
        let synced = Shortcut("k", [.command, .option])
        let file = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PESTO_DATA_DIR"]!).appendingPathComponent("keybindings.json")
        try! JSONEncoder().encode([id: [synced]]).write(to: file)
        registry.reloadOverrides()
        expect(registry.actions.count == builtIn, "a synced keybindings.json keeps the commands")
        expect(registry.action(id)?.shortcuts == [synced], "and their shortcuts from the synced file")

        registry.resetShortcuts(for: id)
        expect(registry.action(id)?.shortcuts == own, "a reset command goes back to its own shortcut")
        registry.resetOverrides()
        expect(registry.actions.count == builtIn, "Reset All keeps the commands")
        expect(!registry.actions.contains { $0.name.contains("Live Folder") }, "none makes a live folder")

        priorities(registry, file: file)
        openPasswordsKey(registry)
        openPasswordsArcWords(registry)
        siteDataKey(registry)
        newTabInGroupKey(registry)
        exitKeys(registry)

        print("Key bindings: \(checks) checks, \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }

    // promise: bug-1512
    /// Arc's Exit is ⎋ by default and is never found as a command by its keys (a Peek and full screen read it); given ⌃E,
    /// ⎋ is no longer Exit and the toasts show ⌃E; with no keys, nothing exits by key and the toasts say no keys.
    @MainActor
    static func exitKeys(_ registry: KeyBindingRegistry) {
        func press(_ key: String, _ code: UInt16, _ mods: NSEvent.ModifierFlags) -> NSEvent? {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0, windowNumber: 0, context: nil,
                             characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)
        }
        guard let esc = press(KeyChord.escape, 53, []), let controlE = press("e", 14, [.control]) else {
            return expect(false, "set up: key events")
        }
        expect(registry.action(ExitShortcut.id)?.name == "Exit", "Exit is a command in Settings ▸ Shortcuts")
        expect(registry.isExit(esc), "⎋ is Exit by default")
        expect(registry.exitKeys == "⎋", "the toasts show ⎋ (\(registry.exitKeys ?? "nil"))")
        expect(registry.action(for: esc)?.id != ExitShortcut.id, "⎋ never finds Exit as a command")
        registry.setShortcuts([Shortcut("e", [.control])], for: ExitShortcut.id)
        expect(registry.isExit(controlE) && !registry.isExit(esc), "given ⌃E, ⌃E is Exit and ⎋ is not")
        expect(registry.exitKeys == "⌃E", "the toasts show ⌃E (\(registry.exitKeys ?? "nil"))")
        registry.setShortcuts([], for: ExitShortcut.id)
        expect(!registry.isExit(esc) && registry.exitKeys == nil, "with no keys nothing exits by key")
        registry.resetShortcuts(for: ExitShortcut.id)
        expect(registry.isExit(esc), "reset, ⎋ is Exit again")
    }

    // promise: bug-905
    /// Open Passwords has ⌥⌘P of its own (bug-905), and no other built-in command takes that chord.
    @MainActor
    static func openPasswordsKey(_ registry: KeyBindingRegistry) {
        let chord = Shortcut("p", [.command, .option])
        expect(registry.action("openPasswords")?.shortcuts == [chord], "Open Passwords is ⌥⌘P")
        let others = registry.actions.filter { $0.id != "openPasswords" && $0.shortcuts.contains(chord) }.map(\.id)
        expect(others.isEmpty, "no other command is ⌥⌘P: \(others)")
    }

    // promise: bug-1543
    /// Arc's command bar names its password manager "Manage Passwords" and finds it by "manage passwords" (Arc 1.177's
    /// binary): Open Passwords answers to those words too, so typing what Arc taught finds it (bug-1543).
    @MainActor
    static func openPasswordsArcWords(_ registry: KeyBindingRegistry) {
        let triggers = registry.action("openPasswords")?.triggers ?? []
        for typed in ["manage passwords", "manage pass", "manage"] {
            expect(triggers.contains { $0.hasPrefix(typed) }, "\"\(typed)\" finds Open Passwords: \(triggers)")
        }
    }

    /// New Tab in Group is Dia's ⌥⌘T, which no other built-in command has. The key opens a new tab in the
    /// open tab's folder, a pinned one included.
    @MainActor
    static func newTabInGroupKey(_ registry: KeyBindingRegistry) {
        let chord = Shortcut("t", [.command, .option])
        expect(registry.action("newTabInGroup")?.shortcuts == [chord], "New Tab in Group is ⌥⌘T")
        let others = registry.actions.filter { $0.id != "newTabInGroup" && $0.shortcuts.contains(chord) }.map(\.id)
        expect(others.isEmpty, "no other command is ⌥⌘T: \(others)")
        func press(_ key: String, _ code: UInt16, _ mods: NSEvent.ModifierFlags) -> NSEvent? {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0, windowNumber: 0, context: nil,
                             characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)
        }
        guard let optionCommandT = press("t", 17, [.command, .option]) else {
            return expect(false, "set up: key events")
        }
        expect(registry.action(for: optionCommandT)?.id == "newTabInGroup", "⌥⌘T runs New Tab in Group")
    }

    /// Clear Site Data and Refresh has no key of its own, so it can't clash with a hyper-key setup, and takes
    /// one from Settings ▸ Shortcuts like any other command (bug-518).
    @MainActor
    static func siteDataKey(_ registry: KeyBindingRegistry) {
        expect(registry.action("clearSiteData")?.shortcuts == [], "Clear Site Data and Refresh has no default shortcut")
        let chord = Shortcut("r", [.command, .option, .shift])
        registry.setShortcuts([chord], for: "clearSiteData")
        expect(registry.action("clearSiteData")?.shortcuts == [chord], "Clear Site Data and Refresh takes ⌥⇧⌘R when it's set")
        registry.resetShortcuts(for: "clearSiteData")
        expect(registry.action("clearSiteData")?.shortcuts == [], "and goes back to none on reset")
    }

    /// Who gets a shortcut's keys, Pesto or the page (bug-374): today's split until the user picks, a pick
    /// saved on the action's chords in keybindings.json, kept through a synced reload, gone on Reset.
    @MainActor
    static func priorities(_ registry: KeyBindingRegistry, file: URL) {
        expect(registry.priority(of: "closeTab") == .preferPesto && registry.priority(of: "find") == .preferWebsites,
               "reserved shortcuts prefer Pesto, the rest websites")
        registry.setPriority(.preferWebsites, for: "closeTab")
        expect(registry.priority(of: "closeTab") == .preferWebsites, "a pick takes")
        expect(registry.isOverridden("closeTab"), "a picked priority can be reset")
        expect(registry.action("closeTab")?.shortcuts == [Shortcut("w", .command)], "picking keeps the keys")
        registry.resetOverrides()
        try! JSONEncoder().encode(KeyBindingOverrides(shortcuts: ["find": [Shortcut("f", .command)]], priorities: ["find": .useBoth]))
            .write(to: file)
        registry.reloadOverrides()
        expect(registry.priority(of: "find") == .useBoth, "a synced keybindings.json brings its priorities")
        registry.resetShortcuts(for: "find")
        expect(registry.priority(of: "find") == .preferWebsites && !registry.isOverridden("find"), "Reset Shortcut to Default resets the priority")
        registry.setPriority(.preferPesto, for: "find")
        registry.setPriority(.preferWebsites, for: "find")
        expect(!registry.isOverridden("find"), "picking the default again leaves nothing to reset")
        registry.resetOverrides()
    }

    // promise: bug-1360
    @MainActor
    static func recordedDeleteShortcuts() {
        let shifted: NSEvent.ModifierFlags = [.command, .shift]
        let cases: [(UInt16, String, String, String)] = [
            (51, "\u{7F}", Shortcut.delete, "⇧⌘⌫"),
            (117, "\u{F728}", Shortcut.forwardDelete, "⇧⌘⌦"),
        ]
        for (code, chars, key, display) in cases {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: shifted,
                                        timestamp: 0, windowNumber: 0, context: nil, characters: chars,
                                        charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code)!
            expect(Shortcut.recordingStep(keyCode: event.keyCode, modifiers: event.modifierFlags.rawValue) == .record,
                   "\(display) records instead of clearing")
            let shortcut = Shortcut.from(event: event)
            expect(shortcut == KeyChord(key: key, modifiers: shifted.rawValue), "record \(display)")
            guard let shortcut else { continue }
            expect(shortcut.matches(event), "\(display) matches its original press")
            let saved = try! JSONEncoder().encode(shortcut)
            expect(try! JSONDecoder().decode(Shortcut.self, from: saved) == shortcut, "\(display) survives saving")
            expect(shortcut.display == display, "show \(display)")
        }
        let plain = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                    timestamp: 0, windowNumber: 0, context: nil, characters: "\u{7F}",
                                    charactersIgnoringModifiers: "\u{7F}", isARepeat: false, keyCode: 51)!
        expect(Shortcut.recordingStep(keyCode: plain.keyCode, modifiers: plain.modifierFlags.rawValue) == .clear,
               "plain ⌫ still clears")
    }

    @MainActor
    static func recordedShortcuts() {
        let shifted: NSEvent.ModifierFlags = [.command, .shift]
        let digits: [(UInt16, String, String)] = [
            (18, "!", "1"), (19, "@", "2"), (20, "#", "3"), (21, "$", "4"), (23, "%", "5"),
            (22, "^", "6"), (26, "&", "7"), (28, "*", "8"), (25, "(", "9"), (29, ")", "0"),
            (19, "\"", "2"), (21, "¤", "4"),
        ]
        let cases = digits.map { ($0.0, $0.1, shifted, Optional($0.2)) } + [
            (19, "2", .command, "2"), (0, "A", shifted, "a"),
            (33, "{", shifted, "["), (24, "+", shifted, "="),
            (48, "\u{19}", .shift, Shortcut.tab), (0, "a", [], nil),
            (19, "@", .shift, nil),
        ]
        for (code, chars, flags, key) in cases {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                        timestamp: 0, windowNumber: 0, context: nil, characters: chars,
                                        charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code)!
            let shortcut = Shortcut.from(event: event)
            expect(shortcut?.key == key, "record \(chars) with \(flags.rawValue) as \(key ?? "none")")
            guard let shortcut else { continue }
            expect(shortcut.flags == flags, "recording keeps the modifiers")
            expect(shortcut.matches(event), "the recorded shortcut matches its original press")
            let saved = try! JSONEncoder().encode(shortcut)
            expect(try! JSONDecoder().decode(Shortcut.self, from: saved) == shortcut, "the recorded shortcut survives saving")
            if let digit = digits.first(where: { $0.0 == code })?.2, flags.contains(.shift) {
                expect(shortcut.display == "⇧⌘\(digit)", "show the digit alongside Shift and Command")
            }
        }
    }
}
