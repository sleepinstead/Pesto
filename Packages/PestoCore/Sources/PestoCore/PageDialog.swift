import Foundation

/// The dialog a page asks for (alert, confirm, prompt, "Leave site?"), drawn as Pesto's own dialogs are.
public enum PageDialog {
    /// The page's OK first, so its answer is AppKit's first-button response, then Cancel when the page can be refused.
    public static func actions(accept: String, cancel: String?) -> DialogActions {
        DialogActions([DialogAction(accept)] + (cancel.map { [DialogAction($0, role: .cancel)] } ?? []))
    }

    /// The card's width over a page `pageWidth` wide: the usual one, narrower where a split pane has no room for it.
    public static func width(usual: Double, pageWidth: Double) -> Double {
        min(usual, max(280, pageWidth - 24))
    }
}
