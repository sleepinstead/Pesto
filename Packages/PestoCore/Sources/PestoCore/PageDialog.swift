import Foundation

/// The dialog a page asks for (alert, confirm, prompt, "Leave site?"), drawn as Pesto's own dialogs are.
public enum PageDialog {
    /// The page's OK first, so its answer is AppKit's first-button response, then Cancel when the page can be refused.
    public static func actions(accept: String, cancel: String?) -> DialogActions {
        DialogActions([DialogAction(accept)] + (cancel.map { [DialogAction($0, role: .cancel)] } ?? []))
    }

    /// The site a page's title names ("journal.example.com says"), for its letter; nil without one ("This page says").
    public static func site(in text: String) -> String? {
        text.split(whereSeparator: \.isWhitespace).map { PermissionPrompt.host(String($0)) }
            .first { $0 == "localhost" || $0.hasPrefix("localhost:") || $0.contains(".") && $0.last != "." }
    }

    /// The card's width over a page `pageWidth` wide: the usual one, narrower where a split pane has no room for it.
    public static func width(usual: Double, pageWidth: Double) -> Double {
        min(usual, max(280, pageWidth - 24))
    }
}
