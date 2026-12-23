import Foundation

/// ⌥⌘V, Arc's "paste clipboard as new tab" (Arc 2023, gone from Arc in March 2024; kept in Pesto by
/// the owner's call, bug-610): the copied link opens as a new tab, other text is searched. In a text field, a
/// page's or Pesto's own, it pastes there, so a stray press never leaves what you write.
public enum PasteAndGo {
    public enum Outcome: Equatable, Sendable {
        /// Paste into the field that has the keys.
        case paste
        /// Open this text as a new tab (an address) or a search.
        case open(String)
        /// Nothing to open: the clipboard holds no text.
        case nothing
    }

    public static func outcome(typing: Bool, clipboard: String?) -> Outcome {
        if typing { return .paste }
        return line(clipboard).map(Outcome.open) ?? .nothing
    }

    /// The clipboard's text on one line, as the New Tab row's Paste and Go reads it: nil when there is
    /// none, or more than an address bar takes.
    public static func line(_ text: String?) -> String? {
        guard let text else { return nil }
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.isEmpty || line.count > 2048 ? nil : line
    }

    /// The row's name in a menu and on the New Tab row; nil: macOS keeps what is copied to itself until it is asked for.
    public static func title(isAddress: Bool?) -> String { isAddress == false ? "Paste and Search" : "Paste and Go" }

    /// Does Pesto take ⌥⌘V before the page sees it? At Prefer Pesto (the default), not while a page's own text
    /// field has the keys: the page gets the press first, as Chrome gives it, so Google Sheets' Paste format
    /// only (⌥⌘V) works (bug-1217). A page that leaves it hands it back, and Pesto pastes there (`outcome`). Pesto's
    /// own fields and a page with no field keep Paste and Go first, since a page doesn't hand ⌥⌘V back there.
    public static func takesBeforePage(_ priority: ShortcutPriority, pageFieldHasKeys: Bool) -> Bool {
        priority.takesBeforePage() && !pageFieldHasKeys
    }
}
