import AppKit

/// Pesto's own sheet for Chromium's "Save password?" (bug-1513): a key tile, "Save password for
/// <host>?", and Save (Return) over Never on This Site and Not Now (Esc). Chromium's own bubble hung from the top right of the
/// window, from a key icon in a toolbar Pesto doesn't draw. The engine hands the prompt over through
/// `AppDelegate.askPasswordSave`, and tests offer a made-up one the same way.
@MainActor
final class PasswordSavePrompts {
    /// The sheet up now and what it asks, for `readout()`.
    private var shown: (dialog: AppDialog, prompt: PasswordSavePrompt)?

    /// Asks `prompt` over `window` in Pesto's sheet and calls `answer` once with what was chosen; closed without a choice
    /// (its window went, or Chromium took the prompt back) answers `.dismissed`. Nil, and `answer` is never called,
    /// when `window` already has a sheet up: the caller then lets Chromium show its own bubble.
    @discardableResult
    func offer(_ prompt: PasswordSavePrompt, over window: NSWindow,
               answer: @escaping (PasswordSavePrompt.Answer) -> Void) -> AppDialog? {
        guard window.attachedSheet == nil else { return nil }
        let dialog = Self.sheet(for: prompt)
        shown = (dialog, prompt)
        dialog.present(over: window) { [weak self] response in
            if self?.shown?.dialog === dialog { self?.shown = nil }
            let button = response == .abort ? nil : response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
            answer(PasswordSavePrompt.answer(button: button))
        }
        return dialog
    }

    /// The sheet for `prompt`, not shown yet.
    static func sheet(for prompt: PasswordSavePrompt) -> AppDialog {
        AppDialog(title: prompt.title, message: PasswordSavePrompt.message, actions: PasswordSavePrompt.actions,
                  picture: .letter(ToastMessage.initial(prompt.host), badge: .key),
                  details: prompt.username.isEmpty ? [] : [.init(label: "Name", value: prompt.username), .init(label: "Password", value: "••••••••")])
    }

    /// For the tests: the title, the buttons and where the sheet is; "none" without one.
    func readout() -> String {
        guard let (dialog, prompt) = shown, let window = dialog.window else { return "none" }
        let buttons = dialog.actions.displayOrder
        return ["title=\(prompt.title)", "message=\(PasswordSavePrompt.message)",
                "buttons=\(buttons.map { dialog.actions.buttons[$0].title }.joined(separator: "|"))",
                "frame=\(NSStringFromRect(window.frame))",
                "onScreen=\(NSScreen.screens.contains { $0.frame.contains(window.frame) } ? 1 : 0)"].joined(separator: " ")
    }
}
