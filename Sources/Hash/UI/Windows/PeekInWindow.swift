import AppKit

// The Peek's card, click catcher and buttons in the browser window, in the host views of PeekInWindowHost.swift, and the
// readouts tests ask for.

extension LittleWindowController {
    private func host(of w: NSWindow) -> PeekInWindowHost? {
        if let card = w as? LittleWindow { return card.host }
        return (w as? PeekDimPanel)?.inWindowHost as? PeekInWindowHost ?? (w as? PeekControlsPanel)?.inWindowHost
    }

    /// The card, catcher or buttons get a host view instead of a window of their own (with the setting on).
    func hostPeekPanel(_ w: NSWindow, in pw: NSWindow) {
        guard PeekInWindowHost.isOn, host(of: w) == nil else { return }
        if let card = w as? LittleWindow { card.draw(in: pw); return }
        guard let content = w.contentView else { return }
        w.contentView = NSView()
        if let dim = w as? PeekDimPanel {
            let h = PeekInWindowHost(content, level: .dim, panel: w)
            dim.inWindowHost = h
            dim.onFrame = { [weak h] in h?.follow() }
        } else if let controls = w as? PeekControlsPanel {
            let h = PeekInWindowHost(content, level: .controls, panel: w)
            h.alphaValue = w.alphaValue
            controls.inWindowHost = h
        }
    }

    /// On the browser window, on top of what is there: a child window, or in its content.
    func attachPeekPanel(_ w: NSWindow, to pw: NSWindow) {
        if let h = host(of: w) { h.attach(to: pw); return }
        pw.addChildWindow(w, ordered: .above)
    }

    func detachPeekPanel(_ w: NSWindow) {
        if let h = host(of: w) { h.removeFromSuperview(); return }
        w.parent?.removeChildWindow(w)
    }

    /// The Peek is in front and has its window's keyboard: its card, its find bar there too, holds the first responder, or
    /// nothing does.
    var hasKeysInWindow: Bool {
        guard let card = window as? LittleWindow, let host = card.host, let bw = card.browserWindow,
              !isParked, !closingPeek, card.isVisible else { return false }
        guard let view = bw.firstResponder as? NSView else { return true }
        return view.isDescendant(of: host)
    }

    /// Whether `event` is over this Peek's card or buttons, drawn in the browser window.
    func inWindowTakes(_ event: NSEvent) -> Bool {
        guard let card = window as? LittleWindow, card.host != nil, !isParked, let bw = card.browserWindow, event.window === bw,
              let root = bw.contentView, let frameView = root.superview,
              let host = PeekInWindowHost.around(root.hitTest(frameView.convert(event.locationInWindow, from: nil))) else { return false }
        return host === card.host || host === controls?.inWindowHost
    }
}

extension MainWindowController {
}

extension LittleFindBar {
}
