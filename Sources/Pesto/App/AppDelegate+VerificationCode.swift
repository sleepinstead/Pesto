import AppKit
import PestoEngine

extension AppDelegate {
    var verificationBrowser: PestoBrowser? {
        guard NSApp.isActive, let key = NSApp.keyWindow, key.attachedSheet == nil else { return nil }
        let browser = keyLittleWindow?.browser ?? mainWindows.first { $0.window === key || $0.window === key.parent }?.currentBrowser
        guard let browser, browser.currentURL.hasPrefix("https://"), browser.hasCommittedLoad else { return nil }
        return browser
    }

    /// Only offer the sheet. A page focusing an input must never open a dialog or obtain a code.
    func watchVerificationFields(in browser: PestoBrowser, initial: Bool = true) {
        guard browser.currentURL.hasPrefix("https://") else { return }
        evaluateCodeField(VerificationField.observe(initial: initial), in: browser, wait: true) { [weak self, weak browser] url in
            guard let self, let browser, let url, !url.isEmpty else { return }
            self.watchVerificationFields(in: browser, initial: false)
            guard self.verificationBrowser === browser, browser.currentURL == url else { return }
            let action = PestoToast.Action("AutoFill", kind: .hue(.blue)) { [weak self, weak browser] in
                guard let self, let browser, self.verificationBrowser === browser, browser.currentURL == url else { return }
                self.autoFillVerificationCode()
            }
            if let little = self.keyLittleWindow {
                if !little.toast.isShown { little.showToast(.verificationCode, action: action) }
            } else if let main = self.main, !main.toast.isShown {
                main.showToast(.verificationCode, action: action)
            }
        }
    }

    @objc func autoFillVerificationCode() {
        guard let browser = verificationBrowser else { return }
        let navigation = browser.navigationStarts
        let token = UUID()
        evaluateCodeField(VerificationField.prepare(token), in: browser) { [weak self, weak browser] url in
            guard let self, let browser, self.verificationBrowser === browser, let url, !url.isEmpty,
                  browser.navigationStarts == navigation, url == browser.currentURL, let host = URL(string: url)?.host,
                  let window = self.keyLittleWindow?.window ?? self.mainWindows.first(where: { $0.currentBrowser === browser })?.window,
                  window.attachedSheet == nil else {
                NSSound.beep()
                return
            }
            let dialog = AppDialog(title: "Fill verification code for \(host)?",
                                   message: "Choose a suggested code or enter it here. Only use a code sent for this site.",
                                   actions: [DialogAction("Fill"), .cancel], input: "", placeholder: "Verification code",
                                   requiresInput: true, inputKind: .oneTimeCode, icon: .tile("ellipsis.message", .blue))
            dialog.present(over: window) { [weak self, weak browser] response in
                let code = dialog.input ?? ""
                dialog.input = ""
                guard response == .alertFirstButtonReturn, !code.isEmpty else { return }
                // The page is key again once the dialog is gone.
                DispatchQueue.main.async {
                    guard let self, let browser, browser.navigationStarts == navigation,
                          browser.currentURL == url, self.verificationBrowser === browser else { return }
                    self.evaluateCodeField(VerificationField.fill(token, code: code), in: browser) {
                        if $0 != "filled" { NSSound.beep() }
                    }
                }
            }
        }
    }

    private func evaluateCodeField(_ script: String, in browser: PestoBrowser, wait: Bool = false,
                                   reply: @escaping @MainActor (String?) -> Void) {
        let params = BrowserManager.jsonObjectString(["expression": script, "returnByValue": true, "awaitPromise": wait])
        let navigation = browser.navigationStarts
        let current = { [weak self, weak browser] in
            guard let self, let browser, browser.navigationStarts == navigation else { return false }
            // Background tabs can install a listener. Only the foreground page can request or receive a code.
            return wait || self.verificationBrowser === browser
        }
        browser.evaluate(inIsolatedWorld: PageScript.world, params: params, ifCurrent: current) { result, _ in
            DispatchQueue.main.async { reply(BrowserManager.stringResult(result)) }
        }
    }
}
