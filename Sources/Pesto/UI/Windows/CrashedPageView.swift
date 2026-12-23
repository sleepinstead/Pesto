import AppKit
import PestoEngine

/// Hears of a page's process ending with the page it was. The engine tells the app only the site
/// (setProcessEventHandler), and two tabs can have the same one, so the page's own report is read on its way there.
@MainActor
enum PageCrashes {
    private typealias EventIMP = @convention(c) (AnyObject, Selector, NSString, NSString, UnsafeRawPointer) -> Void

    static func install(_ crashed: @escaping (PestoBrowser, String) -> Void) {
        let selector = NSSelectorFromString("pageProcessEvent:detail:url:")
        guard let method = class_getInstanceMethod(PestoBrowser.self, selector) else {
            return PestoLog.note("page crashes: the engine doesn't report them")
        }
        let original = unsafeBitCast(method_getImplementation(method), to: EventIMP.self)
        let block: @convention(block) (AnyObject, NSString, NSString, UnsafeRawPointer) -> Void = { page, kind, detail, url in
            original(page, selector, kind, detail, url)
            guard let message = PageCrash.message(kind: kind as String, detail: detail as String), let browser = page as? PestoBrowser else { return }
            // After the engine is done with the page.
            DispatchQueue.main.async { crashed(browser, message) }
        }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }
}

/// The page shown where a crashed one was, over its card as Reader is: Chromium's error pages' own look and colours.
final class CrashedPageView: NSView {
    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: PageCrash.title)
    private let message: NSTextField
    private let button = NSButton()
    private let onReload: () -> Void

    init(message text: String, onReload: @escaping () -> Void) {
        message = NSTextField(wrappingLabelWithString: text)
        self.onReload = onReload
        super.init(frame: .zero)
        wantsLayer = true
        icon.image = Self.sadPage
        title.font = .systemFont(ofSize: 24, weight: .medium)
        message.font = .systemFont(ofSize: 15)
        message.isSelectable = false
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.cornerRadius = 18
        button.target = self
        button.action = #selector(reload)
        button.setAccessibilityLabel(PageCrash.button)
        for v in [icon, title, message, button] { addSubview(v) }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("\(PageCrash.title) \(text)")
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        layer?.backgroundColor = NSColor(hex: dark ? "#202124" : "#FFFFFF").cgColor
        let text = NSColor(hex: dark ? "#9AA0A6" : "#5F6368")
        for label in [title, message] { label.textColor = text }
        icon.contentTintColor = text
        button.layer?.backgroundColor = NSColor(hex: dark ? "#8AB4F8" : "#1A73E8").cgColor
        button.attributedTitle = NSAttributedString(string: PageCrash.button, attributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .medium), .foregroundColor: NSColor(hex: dark ? "#202124" : "#FFFFFF")])
    }

    override func layout() {
        super.layout()
        let width = max(0, min(600, bounds.width - 48)), x = ((bounds.width - width) / 2).rounded()
        let top = max(24, min(130, bounds.height * 0.18)).rounded()
        icon.frame = NSRect(x: x, y: top, width: 36, height: 42)
        title.frame = NSRect(x: x, y: top + 84, width: width, height: 32)
        message.preferredMaxLayoutWidth = width
        let height = message.sizeThatFits(NSSize(width: width, height: .greatestFiniteMagnitude)).height
        message.frame = NSRect(x: x, y: top + 128, width: width, height: height)
        button.frame = NSRect(x: x + width - 84, y: message.frame.maxY + 40, width: 84, height: 36)
    }

    @objc private func reload() { onReload() }

    /// Chromium's sad page, drawn on its 12 by 14 grid: a sheet with a turned corner, two eyes and a frown.
    private static let sadPage: NSImage = {
        let rows = ["#########...", "#.......##..", "#.......###.", "#.......####", "#..........#", "#..#....#..#", "#..#....#..#",
                    "#..........#", "#..........#", "#...####...#", "#..#....#..#", "#..........#", "#..........#", "############"]
        let image = NSImage(size: NSSize(width: 36, height: 42), flipped: true) { _ in
            NSColor.black.setFill()
            for (y, row) in rows.enumerated() {
                for (x, dot) in row.enumerated() where dot == "#" { NSRect(x: x * 3, y: y * 3, width: 3, height: 3).fill() }
            }
            return true
        }
        image.isTemplate = true
        return image
    }()
}
