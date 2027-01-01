import Foundation

public struct DialogAction: Equatable, Sendable {
    public enum Role: Sendable {
        case primary
        case secondary, destructive, cancel
    }

    public let title: String
    public let role: Role

    public init(_ title: String, role: Role = .primary) {
        self.title = title
        self.role = role
    }

    public static let cancel = DialogAction("Cancel", role: .cancel)
}

public struct DialogActions: Equatable, Sendable {
    public let buttons: [DialogAction]

    public init(_ buttons: [DialogAction]) {
        precondition(!buttons.isEmpty, "A dialog needs at least one button")
        self.buttons = buttons
    }

    public var defaultIndex: Int? {
        buttons.firstIndex { [.primary, .destructive].contains($0.role) }
    }

    public var cancelIndex: Int? {
        buttons.firstIndex { $0.role == .cancel } ?? (buttons.count == 1 ? 0 : nil)
    }

    public var displayOrder: [Int] {
        let others = buttons.indices.reversed().filter { $0 != defaultIndex }
        return others + (defaultIndex.map { [$0] } ?? [])
    }

    /// The buttons as rows, each as wide as the card: an answer beside the usual two (Force Quit, Never on This Site) in a
    /// row of its own on top, then Cancel and the main button as wide as each other.
    public var rows: [[Int]] {
        guard buttons.count > 2, defaultIndex != nil else { return [displayOrder] }
        return buttons.indices.filter(isExtra).map { [$0] } + [displayOrder.filter { !isExtra($0) }]
    }

    /// Neither the main button nor Cancel, where a dialog has more than two.
    public func isExtra(_ index: Int) -> Bool {
        buttons.count > 2 && defaultIndex != nil && index != defaultIndex && index != cancelIndex
    }

    /// Titles too long to stand side by side: the main button on top and Cancel last.
    public var stackedOrder: [Int] {
        (defaultIndex.map { [$0] } ?? []) + buttons.indices.filter { $0 != defaultIndex && buttons[$0].role != .cancel }
            + buttons.indices.filter { $0 != defaultIndex && buttons[$0].role == .cancel }
    }

    /// How the button at `index` looks.
    public func kind(at index: Int) -> ButtonKind {
        switch buttons[index].role {
        case .primary: return .main
        case .destructive: return index == defaultIndex ? .red : .grey
        case .secondary, .cancel: return .grey
        }
    }

    public func key(at index: Int) -> String {
        if index == defaultIndex { return "↩" }
        return index == cancelIndex ? "esc" : ""
    }

    public enum KeyOutcome: Equatable, Sendable {
        /// The button at this index is pressed.
        case press(Int)
        /// The key is the dialog's, but it has no button for it.
        case swallow
    }

    /// What a key press does before the dialog's field sees it: Return or Enter presses the default button and Esc
    /// the cancel button, with none of ⇧⌃⌥⌘ held. `hasMarkedText`: the field holds an input method's unfinished
    /// text (a word in kana before it is converted). That Return commits the word and that Esc cancels it, as in
    /// any text field, so the dialog leaves the key to the field. nil: the key goes on to the field.
    public func keyOutcome(keyCode: UInt16, modifiers: UInt, hasMarkedText: Bool) -> KeyOutcome? {
        guard !hasMarkedText, KeyChord.Modifiers(rawValue: modifiers).isDisjoint(with: [.shift, .control, .option, .command]) else { return nil }
        switch keyCode {
        case 36, 76: return defaultIndex.map(KeyOutcome.press) ?? .swallow
        case 53: return cancelIndex.map(KeyOutcome.press) ?? .swallow
        default: return nil
        }
    }

    /// `held`: the default action is off for now, as Add Extension is for the install sheet's first half second (bug-998).
    public func isEnabled(at index: Int, input: String?, requiresInput: Bool, held: Bool = false) -> Bool {
        index != defaultIndex || !held && (!requiresInput || !(input ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}
