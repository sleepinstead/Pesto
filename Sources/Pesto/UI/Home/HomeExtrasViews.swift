import AppKit

/// What the home page's extras (PestoCore HomeExtra) show, as the window gathers it when the page shows.
struct HomeExtrasData {

    /// The page's switches (AppSettings.homePage).
    var choices = HomePageChoices()
    var greeting = ""
    var spaceTitle = ""
    /// The Default Browser bar at the page's foot, and the other browser's name for its buttons.
    var defaultBar: HomeDefaultBrowser.Bar = .none
    /// How many sites Remove (or Hide) has taken off the row, for Show Removed Sites.
    var removedSites = 0
    /// Sites for This Space Only is ticked: the row is the focused space's own (bug-1920).
    var ownSites = false
    /// An incognito or Blank Window: no Sites, Add Website… or Edit Theme… (MainWindowController.homeIsPrivate).
    var isPrivate = false
    /// The shortcut tip: its key caps (⇧, ⌘, T) and what it does.
    var tip: (keys: [String], text: String)?
}

/// What a click on an extra asks the window for.
enum HomeExtraAction {
    case open(String)
    /// The Default Browser bar: macOS's own confirmation now, or for a week; its ×; at the week's end, Keep Pesto or go
    /// back to the browser before.
    case setDefault, tryDefault, dismissDefault, keepDefault, switchBack
    /// The cards dragged into a new order (their hosts, left to right).
    case reorder([String])
    case pin(FrequentSites.Site), unpin(FrequentSites.Site)
    /// A switch in the page's menu (right-click it).
    case toggle(HomeExtra)
    /// Add Website…: the address and name as typed.
    case addWebsite(url: String, name: String)
    /// A card's Edit…: the card, and its new address and name as typed.
    case editSite(FrequentSites.Site, url: String, name: String)
    /// A card's Remove, Move Left and Move Right (by host, -1 or +1); the page's Show Removed Sites.
    case removeSite(FrequentSites.Site), moveSite(String, Int), showRemovedSites
    /// Sites for This Space Only in the page's menu (bug-1920).
    case ownSites
    /// The corner button's Background ▸ one of its pictures, or Choose a Picture… (bug-1684).
    case background(HomeBackground.Kind), chooseBackgroundPicture
    /// The New Note tile.
    case newNote
}

/// The Default Browser bar at the page's foot: its two buttons, the quiet one grey and the main one blue, and a × at the end.
final class HomeDefaultBar: NSView {
    var light = true { didSet { restyle() } }
    var onPrimary: (() -> Void)?
    var onSecondary: (() -> Void)?
    var onClose: (() -> Void)?
    private lazy var secondary = FlatButton("", size: .medium) { [weak self] in self?.onSecondary?() }
    private lazy var primary = FlatButton("", kind: .hue(.blue), size: .medium) { [weak self] in self?.onPrimary?() }
    private lazy var close = GlyphButton("xmark", points: 11, label: "Close") { [weak self] _ in self?.onClose?() }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for b in [secondary, primary, close] as [NSView] { addSubview(b) }
        restyle()
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    func show(_ bar: HomeDefaultBrowser.Bar) {
        switch bar {
        case .none: return
        case .ask: (secondary.title, primary.title) = (HomeDefaultBrowser.tryLabel, HomeDefaultBrowser.setLabel)
        case .trialEnded(let previous): (secondary.title, primary.title) = (HomeDefaultBrowser.switchBackLabel(previous: previous), HomeDefaultBrowser.keepLabel)
        }
        needsLayout = true
    }

    /// As wide as its buttons, for the page to centre it.
    var fittingWidth: CGFloat { secondary.intrinsicContentSize.width + 8 + primary.intrinsicContentSize.width + 6 + 28 }

    private func restyle() {
        close.tint = (light ? NSColor.black : .white).withAlphaComponent(0.45)
        // The page's ground says whether they are light or dark, not the Mac.
        appearance = NSAppearance(named: light ? .aqua : .darkAqua)
    }

    override func layout() {
        super.layout()
        var x: CGFloat = 0
        for (b, width, gap) in [(secondary, secondary.intrinsicContentSize.width, 8), (primary, primary.intrinsicContentSize.width, 6), (close, 28, 0)] as [(NSView, CGFloat, CGFloat)] {
            b.frame = NSRect(x: x, y: (bounds.height - 28) / 2, width: width, height: 28)
            x += width + gap
        }
    }
}

/// One key cap in the page's greys, the tooltips' design (ArcTooltipLabel): a face over a darker edge 2.5 pt deeper at
/// the bottom, 19 pt tall; wider for a word (tab). The shortcut tip's keys and the search's "Search YouTube  tab" hint.
final class HomeKeycap: NSView {
    var light = true { didSet { restyle() } }
    var text = "" {
        didSet {
            glyph.stringValue = text == "⇥" ? "tab" : text
            needsLayout = true
        }
    }
    static let height: CGFloat = 19
    private let face = NSView()
    private let glyph = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 4.5
        layer?.cornerCurve = .continuous
        face.wantsLayer = true
        face.layer?.cornerRadius = 3.5
        face.layer?.cornerCurve = .continuous
        addSubview(face)
        glyph.font = .systemFont(ofSize: 10, weight: .bold)
        glyph.alignment = .center
        face.addSubview(glyph)
        restyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    var fittingWidth: CGFloat { max(Self.height, ceil(glyph.attributedStringValue.size().width) + 10) }

    private func restyle() {
        let ink: NSColor = light ? .black : .white
        // Solid, so the edge doesn't show through the face: a step off the page each way.
        layer?.backgroundColor = (light ? NSColor(white: 0.78, alpha: 1) : NSColor(white: 0.24, alpha: 1)).cgColor
        face.layer?.backgroundColor = (light ? NSColor(white: 1, alpha: 1) : NSColor(white: 0.42, alpha: 1)).cgColor
        glyph.textColor = ink.withAlphaComponent(light ? 0.62 : 0.82)
    }

    override func layout() {
        super.layout()
        // The face 1 pt in at the sides and top, 2.5 pt short of the bottom (y up here: it starts 2.5 pt up).
        face.frame = NSRect(x: 1, y: 2.5, width: bounds.width - 2, height: bounds.height - 3.5)
        let gh = ceil(glyph.intrinsicContentSize.height)
        glyph.frame = NSRect(x: -2, y: (face.frame.height - gh) / 2, width: face.frame.width + 4, height: gh)
    }
}

/// The shortcut tip at the page's foot: the shortcut as key caps (HomeKeycap), then what it does.
final class HomeTipView: NSView {
    var light = true { didSet { restyle() } }
    private var caps: [HomeKeycap] = []
    private let label = NSTextField(labelWithString: "")
    private static let capGap: CGFloat = 3
    private static let capsToText: CGFloat = 7

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 12)
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    func show(keys: [String], text: String) {
        for c in caps { c.removeFromSuperview() }
        caps = keys.map { k in
            let cap = HomeKeycap()
            cap.text = k
            addSubview(cap)
            return cap
        }
        label.stringValue = text
        restyle()
        needsLayout = true
    }

    var fittingWidth: CGFloat {
        let capsW = caps.reduce(0) { $0 + $1.fittingWidth + Self.capGap }
        return (caps.isEmpty ? 0 : capsW - Self.capGap + Self.capsToText) + ceil(label.attributedStringValue.size().width) + 4
    }

    private func restyle() {
        let ink: NSColor = light ? .black : .white
        for c in caps { c.light = light }
        label.textColor = ink.withAlphaComponent(light ? 0.45 : 0.5)
    }

    override func layout() {
        super.layout()
        let h = bounds.height
        var x: CGFloat = max(0, (bounds.width - fittingWidth) / 2)
        for c in caps {
            c.frame = NSRect(x: x, y: (h - HomeKeycap.height) / 2, width: c.fittingWidth, height: HomeKeycap.height)
            x += c.fittingWidth + Self.capGap
        }
        if !caps.isEmpty { x += Self.capsToText - Self.capGap }
        let lh = ceil(label.intrinsicContentSize.height)
        label.frame = NSRect(x: x - 2, y: (h - lh) / 2 - 0.5, width: max(0, bounds.width - x + 2), height: lh)
    }
}
