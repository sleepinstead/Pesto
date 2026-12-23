import PestoCore
import Testing

struct DialogActionsTests {
    @Test func destructiveConfirmationKeepsResponseOrderButPutsCancelOnTheLeft() {
        let actions = DialogActions([DialogAction("Delete Folder", role: .destructive), .cancel])
        #expect(actions.buttons[0].title == "Delete Folder")
        #expect(actions.buttons[0].role == .destructive)
        #expect(actions.displayOrder == [1, 0])
        #expect(actions.defaultIndex == 0)
        #expect(actions.cancelIndex == 1)
        #expect(actions.key(at: 0) == "↩")
        #expect(actions.key(at: 1) == "esc")
    }

    @Test func threeButtonsKeepForceQuitSeparateFromTheDefaultAction() {
        let actions = DialogActions([DialogAction("Try Again"), DialogAction("Force Quit", role: .destructive), .cancel])
        #expect(actions.displayOrder == [2, 1, 0])
        #expect(actions.defaultIndex == 0)
        #expect(actions.cancelIndex == 2)
        #expect(actions.key(at: 1).isEmpty)
    }

    @Test func twoButtonsShareARowAndThreePutTheMainOneOnTop() {
        #expect(DialogActions([DialogAction("Delete", role: .destructive), .cancel]).rows == [[1, 0]])
        let three = DialogActions([DialogAction("Save"), .cancel, DialogAction("Never on This Site", role: .secondary)])
        #expect(three.rows == [[0], [2, 1]])
        #expect(DialogActions([DialogAction("OK")]).rows == [[0]])
        // Nothing stands out: they stay together.
        let none = DialogActions([DialogAction("A", role: .secondary), DialogAction("B", role: .secondary), .cancel])
        #expect(none.rows == [none.displayOrder])
    }

    @Test func titlesTooLongForARowStackWithCancelLast() {
        let sync = DialogActions([DialogAction("Use That Sidebar"), .cancel, DialogAction("Replace It with This Mac’s", role: .secondary)])
        #expect(sync.stackedOrder == [0, 2, 1])
    }

    @Test func theMainButtonsColourSaysWhatItDoes() {
        #expect(DialogActions([DialogAction("Save"), .cancel]).kind(at: 0) == .hue(.blue))
        #expect(DialogActions([DialogAction("Add", role: .adding), .cancel]).kind(at: 0) == .hue(.green))
        #expect(DialogActions([DialogAction("Delete", role: .destructive), .cancel]).kind(at: 0) == .hue(.red))
        #expect(DialogActions([DialogAction("Delete", role: .destructive), .cancel]).kind(at: 1) == .grey)
        // Force Quit beside Try Again: red words on grey, so one button stands out.
        #expect(DialogActions([DialogAction("Try Again"), DialogAction("Force Quit", role: .destructive), .cancel]).kind(at: 1) == .greyRed)
        #expect(DialogActions([DialogAction("Update", role: .adding), .cancel]).defaultIndex == 0)
    }

    @Test func singleAcknowledgementAcceptsReturnAndEscape() {
        let actions = DialogActions([DialogAction("OK")])
        #expect(actions.defaultIndex == 0)
        #expect(actions.cancelIndex == 0)
        #expect(actions.displayOrder == [0])
    }

    @Test func cancellationIsExplicitRatherThanGuessedFromTheTitle() {
        let actions = DialogActions([DialogAction("Allow"), DialogAction("Block", role: .cancel)])
        #expect(actions.cancelIndex == 1)
        #expect(actions.buttons[1].title == "Block")
        let secondary = DialogActions([DialogAction("Other", role: .secondary), DialogAction("Close", role: .cancel)])
        #expect(secondary.defaultIndex == nil)
        #expect(secondary.displayOrder == [1, 0])
        #expect(secondary.key(at: 0).isEmpty)
        #expect(DialogActions([DialogAction("Yes"), DialogAction("No", role: .secondary)]).cancelIndex == nil)
    }

    @Test(arguments: [nil, "", "   ", "\n\t"] as [String?])
    func emptyInputDisablesOnlyTheDefaultAction(_ input: String?) {
        let actions = DialogActions([DialogAction("Rename"), .cancel])
        #expect(!actions.isEnabled(at: 0, input: input, requiresInput: true))
        #expect(actions.isEnabled(at: 1, input: input, requiresInput: true))
        #expect(actions.isEnabled(at: 0, input: input, requiresInput: false))
    }

    @Test func nonemptyInputEnablesSubmission() {
        let actions = DialogActions([DialogAction("Rename"), .cancel])
        #expect(actions.isEnabled(at: 0, input: " Work ", requiresInput: true))
    }

    /// The install sheet's Add Extension is off for its first half second (bug-998); Cancel never is, and a name typed
    /// doesn't turn a held default back on.
    @Test(.bug(id: "bug-998"))
    func aHeldDefaultIsOffAndNothingElseIs() {
        let install = DialogActions([DialogAction("Add Extension"), .cancel])
        #expect(!install.isEnabled(at: 0, input: nil, requiresInput: false, held: true))
        #expect(install.isEnabled(at: 1, input: nil, requiresInput: false, held: true))
        #expect(install.isEnabled(at: 0, input: nil, requiresInput: false, held: false))
        let rename = DialogActions([DialogAction("Rename"), .cancel])
        #expect(!rename.isEnabled(at: 0, input: "Work", requiresInput: true, held: true))
    }

    @Test func returnAndEnterPressTheDefaultAndEscTheCancel() {
        let actions = DialogActions([DialogAction("Rename"), .cancel])
        #expect(actions.keyOutcome(keyCode: 36, modifiers: 0, hasMarkedText: false) == .press(0))
        #expect(actions.keyOutcome(keyCode: 76, modifiers: 0, hasMarkedText: false) == .press(0))
        #expect(actions.keyOutcome(keyCode: 53, modifiers: 0, hasMarkedText: false) == .press(1))
        // Caps Lock (1 << 16) and fn (1 << 23) aren't held for a shortcut.
        #expect(actions.keyOutcome(keyCode: 36, modifiers: 1 << 16 | 1 << 23, hasMarkedText: false) == .press(0))
        // A dialog without such a button still keeps the key from the field.
        let noDefault = DialogActions([DialogAction("Other", role: .secondary), DialogAction("Close", role: .cancel)])
        #expect(noDefault.keyOutcome(keyCode: 36, modifiers: 0, hasMarkedText: false) == .swallow)
        let noCancel = DialogActions([DialogAction("Yes"), DialogAction("No", role: .secondary)])
        #expect(noCancel.keyOutcome(keyCode: 53, modifiers: 0, hasMarkedText: false) == .swallow)
    }

    @Test func otherKeysAndChordsGoToTheField() {
        typealias M = KeyChord.Modifiers
        let actions = DialogActions([DialogAction("Rename"), .cancel])
        for held in [M.shift, .control, .option, .command] {
            #expect(actions.keyOutcome(keyCode: 36, modifiers: held.rawValue, hasMarkedText: false) == nil)
            #expect(actions.keyOutcome(keyCode: 53, modifiers: held.rawValue, hasMarkedText: false) == nil)
        }
        #expect(actions.keyOutcome(keyCode: 8, modifiers: 0, hasMarkedText: false) == nil)
    }

    /// Japanese typed as kana in Rename Space…: the Return that picks the conversion commits the word and the dialog
    /// stays, and Esc cancels the conversion, as in any text field. The next Return renames, the next Esc cancels.
    @Test func returnAndEscDuringAnInputMethodsTextAreTheInputMethods() {
        let actions = DialogActions([DialogAction("Rename"), .cancel])
        for keyCode: UInt16 in [36, 76, 53] {
            #expect(actions.keyOutcome(keyCode: keyCode, modifiers: 0, hasMarkedText: true) == nil)
        }
    }
}
