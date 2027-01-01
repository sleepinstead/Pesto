import AppKit
import HashCore

/// An incognito window's one line (HashCore IncognitoPage). Clicks go through to what is behind.
final class IncognitoLineView: NSView {
    /// With the search box under it (IncognitoPage.lineFrame).
    private let search: Bool
    private let line = NSTextField(labelWithString: IncognitoPage.line)
    /// Typing goes to the command bar while nothing else has the keys, as the home page's does to its box.
    var onType: ((String) -> Void)?
    var onSearch: (() -> Void)?

    init(search: Bool = false) {
        self.search = search
        super.init(frame: .zero)
        line.font = .systemFont(ofSize: IncognitoPage.lineSize)
        line.textColor = NSColor(srgbRed: 198.0 / 255, green: 200.0 / 255, blue: 204.0 / 255, alpha: 1)
        line.alignment = .center
        line.lineBreakMode = .byTruncatingTail
        addSubview(line)
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var acceptsFirstResponder: Bool { onType != nil }
    override func keyDown(with event: NSEvent) {
        if let text = HomePageView.typed(event) { onType?(text); return }
        if HomePageView.isReturn(event) { onSearch?(); return }
        super.keyDown(with: event)
    }

    override func layout() {
        super.layout()
        line.frame = IncognitoPage.lineFrame(cardWidth: bounds.width, cardHeight: bounds.height, search: search)
    }
}
