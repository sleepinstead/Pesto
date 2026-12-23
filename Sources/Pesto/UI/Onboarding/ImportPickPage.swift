import AppKit
import UniformTypeIdentifiers

/// Where to import from down the left, and what comes over at the right.
final class ImportPickPage: ImportPageView {
    static let rail: CGFloat = 210
    private let side = SettingsLayerView(fill: SettingsPalette.list), line = SettingsLayerView(fill: SettingsPalette.hairline)
    private let heading = settingsLabel("Import from", 15, 20, .title, SettingsPalette.title)
    private let scroll = NSScrollView(), list = FlippedView()
    private let browsers: [ImportSourceRow]
    private let pane = FlippedView()
    private var shown: Pane?
    private var content: ImportPane?

    /// What the right side is; one is built anew when it changes, and follows the model till then.
    private enum Pane: Equatable {
        case loading, access, message(String, String), file
        case rows([ImportPart])
        case list(ImportFlowModel.List)
    }

    override init(model: ImportFlowModel) {
        browsers = model.sources.map { source in ImportSourceRow(source) { model.select(source) } }
        super.init(model: model)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.verticalScrollElasticity = .none
        scroll.automaticallyAdjustsContentInsets = false
        scroll.documentView = list
        browsers.forEach(list.addSubview)
        [side, line, heading, scroll, pane].forEach(addSubview)
        scroll.setAccessibilityRole(.radioGroup)
        scroll.setAccessibilityLabel("Import from")
    }
    required init?(coder: NSCoder) { fatalError() }

    private var wanted: Pane {
        if model.needsFullDiskAccess { return .access }
        if model.source?.needsExportedFile == true { return .file }
        if let list = model.list { return .list(list) }
        if let error = model.loadError { return .message("Couldn’t read \(model.source?.name ?? "")", error) }
        guard let offer = model.offer else { return .loading }
        let rows = offer.rows
        if rows.isEmpty {
            let unreadable = model.plan?.skipped.contains { $0.reason == .unreadable } == true
            return .message("Nothing to bring over", unreadable ? "Pesto couldn’t read \(offer.browser)’s files." : "\(offer.browser) has nothing Pesto can use.")
        }
        return .rows(rows.map(\.part))
    }

    override func refresh() {
        for row in browsers { row.isChosen = row.source == model.source }
        let wanted = wanted
        // A file's pane is one for Safari and another for bookmarks.
        if wanted != shown || (wanted == .file && content?.source != model.source) {
            shown = wanted
            content?.removeFromSuperview()
            let new = make(wanted)
            content = new
            pane.addSubview(new)
            needsLayout = true
        }
        content?.refresh()
        content?.needsLayout = true
    }

    private func make(_ pane: Pane) -> ImportPane {
        let from = "Bring over from \(model.source?.name ?? "")"
        switch pane {
        case .loading: return ImportMessagePane(model, title: from, loading: true)
        case .access:
            return ImportMessagePane(model, title: from, symbol: "lock.fill", color: .blue, words: "Let Pesto read \(model.source?.name ?? "")",
                                     detail: "Turn on Pesto in Full Disk Access, then come back.", button: "Open Full Disk Access")
        case .message(let words, let detail): return ImportMessagePane(model, title: from, symbol: "tray.fill", color: .gray, words: words, detail: detail)
        case .file: return ImportFilePane(model)
        case .rows(let parts): return ImportRowsPane(model, title: from, parts: parts)
        case .list(let list): return ImportListPane(model, list)
        }
    }

    override func layout() {
        super.layout()
        // Beside a window too narrow for both, the browsers are their icons alone.
        let rail: CGFloat = bounds.width < 560 ? 62 : Self.rail
        heading.isHidden = rail < Self.rail
        side.frame = NSRect(x: 0, y: 0, width: rail, height: bounds.height)
        line.frame = NSRect(x: rail - 1, y: 0, width: 1, height: bounds.height)
        heading.frame = NSRect(x: 18 - 2, y: 16, width: rail - 26, height: 20)
        scroll.frame = NSRect(x: 0, y: 52, width: rail - 1, height: max(0, bounds.height - 52))
        list.frame = NSRect(x: 0, y: 0, width: rail - 1, height: max(scroll.frame.height, CGFloat(browsers.count) * 42 - 2 + 12))
        for (i, row) in browsers.enumerated() { row.frame = NSRect(x: 10, y: CGFloat(i) * 42, width: rail - 20, height: 40) }
        pane.frame = NSRect(x: rail, y: 0, width: bounds.width - rail, height: bounds.height)
        content?.frame = pane.bounds
    }
}

/// The right side: its name, what is on it, and the buttons under it.
class ImportPane: NSView {
    let model: ImportFlowModel
    let source: ImportSource?
    private let title: NSTextField
    private let back: GlyphButton?
    fileprivate let buttons = ImportButtons()

    init(_ model: ImportFlowModel, title: String, back: (() -> Void)? = nil) {
        self.model = model
        source = model.source
        self.title = settingsLabel(title, 15, 20, .title, SettingsPalette.title)
        self.back = back.map { act in GlyphButton("chevron.left", label: "Back") { _ in act() } }
        super.init(frame: .zero)
        [self.title, buttons].forEach(addSubview)
        if let b = self.back { addSubview(b) }
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    /// Room for what is on it, between the name and the buttons.
    fileprivate var room: NSRect { NSRect(x: 20, y: 52, width: bounds.width - 40, height: max(0, bounds.height - 52 - 14 - 36 - 20)) }

    override func layout() {
        super.layout()
        back?.frame = NSRect(x: 12, y: 12, width: 28, height: 28)
        title.frame = NSRect(x: (back == nil ? 20 : 44) - 2, y: 16, width: bounds.width - 60, height: 20)
        buttons.frame = NSRect(x: 20, y: bounds.height - 56, width: bounds.width - 40, height: 36)
    }

    func refresh() { buttons.show([leave, .init(title: "Import", key: "↩", kind: .hue(.blue), enabled: !model.parts.isEmpty) { [model] in model.start() }]) }
    fileprivate var leave: ImportButtons.Button { .init(title: model.mode.leaveTitle, key: "esc") { [model] in model.leave() } }
}

private final class ImportRowsPane: ImportPane {
    private let box: ImportBox
    private let rows: [(part: ImportPart, view: ImportRowView)]

    init(_ model: ImportFlowModel, title: String, parts: [ImportPart]) {
        let offered = model.offer?.rows ?? []
        rows = parts.map { part in
            let control: NSView
            switch offered.first(where: { $0.part == part })?.control {
            case .toggle:
                let v = SettingsSwitch(label: part.title)
                v.changed = { model.turn(part, on: $0) }
                control = v
            case .file: control = FlatButton("Choose File") { model.fileName == nil ? ImportFile.choose(for: model) : model.clearFile() }
            default: control = FlatButton("Choose", label: "Choose \(part.title)") { model.open(part) }
            }
            return (part, ImportRowView(symbol: part.symbol, color: part.tile, title: part.title, control: control))
        }
        box = ImportBox(rows.map(\.view), rowHeight: 48)
        super.init(model, title: title)
        addSubview(box)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        box.frame = NSRect(x: room.minX, y: room.minY, width: room.width, height: min(room.height, box.fullHeight))
    }
    override func refresh() {
        super.refresh()
        let offered = model.offer?.rows ?? []
        for (part, view) in rows {
            guard let row = offered.first(where: { $0.part == part }) else { continue }
            let error = part == .passwords ? model.fileError : nil
            view.show(detail: error ?? row.detail, value: row.value, failed: error != nil)
            switch row.control {
            case .toggle(let on): (view.control as? SettingsSwitch)?.isOn = on
            case .file(let has): (view.control as? FlatButton)?.title = has ? "Remove" : "Choose File"
            case .choose: break
            }
        }
    }
}

private final class ImportListPane: ImportPane {
    private let box: ImportBox
    private let isOn: () -> [Bool]

    init(_ model: ImportFlowModel, _ list: ImportFlowModel.List) {
        let rows: [ImportCheckRow]
        let title: String
        switch list {
        case .spaces:
            title = ImportPart.spaces.title
            let spaces = model.plan?.spaces ?? []
            rows = spaces.enumerated().map { i, space in
                ImportCheckRow(icon: Self.icon(space), title: space.title, detail: "\(space.itemCount) tab\(space.itemCount == 1 ? "" : "s")") { model.toggle(space: i) }
            }
            isOn = { spaces.indices.map(model.pickedSpaces.contains) }
        case .profiles:
            title = ImportPart.passwords.title
            let profiles = model.profiles
            rows = profiles.map { p in ImportCheckRow(icon: .symbol("person.fill", SettingsRow.Tile.Color.gray.nsColor), title: p.name, detail: "") { model.toggle(profile: p.id) } }
            isOn = { profiles.map { model.pickedProfiles.contains($0.id) } }
        case .extensions:
            title = ImportPart.extensions.title
            let extensions = model.extensions
            rows = extensions.map { e in
                // Arc keeps extensions per profile: which ones it goes to (bug-131).
                let detail = e.isEnabled ? model.profileNames(of: e)?.joined(separator: ", ") ?? "" : "Turned off in \(model.source?.name ?? "")"
                return ImportCheckRow(icon: e.icon.map { .image($0) } ?? .symbol("puzzlepiece.extension.fill", SettingsRow.Tile.Color.purple.nsColor),
                                      title: e.name, detail: detail) { model.toggle(extension: e.id) }
            }
            isOn = { extensions.map { model.pickedExtensions.contains($0.id) } }
        }
        box = ImportBox(rows, rowHeight: 44)
        super.init(model, title: title) { model.leave() }
        addSubview(box)
    }
    required init?(coder: NSCoder) { fatalError() }

    private static func icon(_ space: ImportedSpace) -> ImportCheckRow.Icon {
        if let symbol = space.symbol {
            return .symbol(symbol, (space.theme?.accent ?? space.theme?.colors.first).map { NSColor(hex: $0) } ?? SettingsPalette.blue)
        }
        return space.emoji.isEmpty ? .symbol("square.stack.3d.up.fill", SettingsPalette.blue) : .emoji(space.emoji)
    }

    override func layout() {
        super.layout()
        box.frame = NSRect(x: room.minX, y: room.minY, width: room.width, height: min(room.height, box.fullHeight))
    }
    override func refresh() {
        for (row, on) in zip(box.rows, isOn()) { (row as? ImportCheckRow)?.isOn = on }
        let all = model.allOfListPicked
        buttons.show([.init(title: all ? "Select None" : "Select All") { [model] in model.pickList(all: !all) },
                      .init(title: "Done", key: "↩", kind: .hue(.blue)) { [model] in model.leave() }])
    }
}

/// A few words in the middle: macOS keeps the browser private, it can't be read, or it has nothing.
private final class ImportMessagePane: ImportPane {
    private let tile: SettingsTileView?
    private let words: NSTextField, detail: NSTextField
    private let button: String?
    private let spinner = NSProgressIndicator()

    init(_ model: ImportFlowModel, title: String, loading: Bool = false, symbol: String = "", color: SettingsRow.Tile.Color = .gray, words: String = "", detail: String = "",
         button: String? = nil) {
        tile = loading ? nil : SettingsTileView(symbol: symbol, color: color.nsColor)
        self.words = ImportLabel(words, 16, 21, .title, SettingsPalette.title, centred: true)
        self.detail = ImportLabel(detail, 13, 19, .regular, SettingsPalette.body, lines: 0, centred: true)
        self.button = button
        super.init(model, title: title)
        [self.words, self.detail].forEach(addSubview)
        if let tile { addSubview(tile) }
        guard loading else { return }
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.startAnimation(nil)
        addSubview(spinner)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let height = detail.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: room.width, height: 200)).height.rounded(.up) ?? 19
        let top = (room.midY - (44 + 14 + 21 + 5 + height) / 2).rounded()
        tile?.frame = NSRect(x: room.midX - 22, y: top, width: 44, height: 44)
        words.frame = NSRect(x: room.minX, y: top + 58, width: room.width, height: 21)
        detail.frame = NSRect(x: room.minX, y: top + 84, width: room.width, height: height)
        spinner.frame = NSRect(x: room.midX - 8, y: room.midY - 8, width: 16, height: 16)
    }
    override func refresh() {
        guard let button else { return super.refresh() }
        buttons.show([leave, .init(title: button, key: "↩", kind: .hue(.blue)) { [model] in model.openFullDiskAccessSettings() }])
    }
}

@MainActor
enum ImportFile {
    static func choose(for model: ImportFlowModel) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = model.fileTypes.contains(.folder)
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = model.fileTypes
        panel.prompt = "Choose"
        if panel.runModal() == .OK, let url = panel.url { model.readFile(url) }
    }
}

/// Safari's data, or bookmarks out of any browser: how to get the file, and where it goes.
private final class ImportFilePane: ImportPane {
    private let steps: ImportBox
    private let drop: ImportDropBox

    init(_ model: ImportFlowModel) {
        let safari = model.source?.kind == .safari
        let words = safari ? ["Open Safari", "Choose File, then Export Browsing Data to File", "Drop the exported file below"]
            : ["Export your bookmarks from any browser", "Drop the HTML file below"]
        steps = ImportBox(words.enumerated().map { ImportStepRow($0 + 1, $1) }, rowHeight: 44)
        drop = ImportDropBox(model)
        super.init(model, title: safari ? "Bring over from Safari" : "Bring over bookmarks")
        [steps, drop].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        steps.frame = NSRect(x: room.minX, y: room.minY, width: room.width, height: steps.fullHeight)
        drop.frame = NSRect(x: room.minX, y: steps.frame.maxY + 14, width: room.width, height: min(112, max(56, room.maxY - steps.frame.maxY - 14)))
    }
    override func refresh() {
        super.refresh()
        drop.refresh()
    }
}

private final class ImportDropBox: PressView {
    private let model: ImportFlowModel
    private let remove: FlatButton
    private var targeted = false { didSet { if targeted != oldValue { needsDisplay = true } } }
    private var fileName: String?, words = "", error: String?, reading = false

    init(_ model: ImportFlowModel) {
        self.model = model
        remove = FlatButton("Remove") { model.clearFile() }
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL])
        addSubview(remove)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var ringCorner: CGFloat { 10 }
    override func enabledChanged() {}

    func refresh() {
        fileName = model.fileName
        words = model.fileWords
        error = model.fileError
        reading = model.readingFile
        remove.isHidden = fileName == nil
        isEnabled = fileName == nil && !reading
        needsDisplay = true
    }
    override func layout() {
        super.layout()
        let size = remove.intrinsicContentSize
        remove.frame = NSRect(x: bounds.width - 12 - size.width, y: (bounds.midY - size.height / 2).rounded(), width: size.width, height: size.height)
    }
    override func draw(_ dirtyRect: NSRect) {
        if let fileName {
            Draw.box(bounds, corner: 10, SettingsPalette.card)
            Draw.edge(bounds, corner: 10, SettingsPalette.hairline)
            Draw.tile("doc.fill", SettingsRow.Tile.Color.green.nsColor, .white, in: NSRect(x: 12, y: bounds.midY - 18, width: 36, height: 36))
            let width = remove.frame.minX - 10 - 60
            Draw.text(fileName, .systemFont(ofSize: 13, weight: .medium), SettingsPalette.title, in: NSRect(x: 60, y: bounds.midY - 17, width: width, height: 18))
            Draw.text(words, .systemFont(ofSize: 12), SettingsPalette.faint, in: NSRect(x: 60, y: bounds.midY + 1, width: width, height: 16))
            return
        }
        if hovered || targeted { Draw.box(bounds, corner: 10, targeted ? SettingsPalette.chosenRow : SettingsPalette.hoveredRow) }
        let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75), xRadius: 9.25, yRadius: 9.25)
        edge.lineWidth = 1.5
        edge.setLineDash([5, 4], count: 2, phase: 0)
        (targeted ? SettingsPalette.blue : SettingsPalette.switchOff).setStroke()
        edge.stroke()
        let top = bounds.midY - (error == nil ? 25 : 33)
        Draw.symbol("square.and.arrow.down", 17, .medium, SettingsPalette.body, in: NSRect(x: 0, y: top, width: bounds.width, height: 22))
        let font = NSFont.systemFont(ofSize: 13, weight: .medium), line = NSRect(x: 0, y: top + 30, width: bounds.width, height: 18)
        if reading { return Draw.text("Reading…", font, SettingsPalette.title, in: line, alignment: .center) }
        let lead = "Drop the file here, or ", link = "choose it", width = Draw.width(lead, font), all = width + Draw.width(link, font), x = (bounds.width - all) / 2
        Draw.text(lead, font, SettingsPalette.title, in: NSRect(x: x, y: line.minY, width: width + 4, height: 18))
        Draw.text(link, font, SettingsPalette.link, in: NSRect(x: x + width, y: line.minY, width: all - width + 4, height: 18))
        if let error { Draw.text(error, .systemFont(ofSize: 12), SettingsPalette.error, in: NSRect(x: 12, y: line.maxY + 1, width: bounds.width - 24, height: 16), alignment: .center) }
    }
    override func press() { ImportFile.choose(for: model) }
    override func accessibilityRole() -> NSAccessibility.Role? { fileName == nil ? .button : .group }
    override func accessibilityLabel() -> String? { fileName.map { "\($0), \(words)" } ?? "Choose the exported file" }
    override func accessibilityChildren() -> [Any]? { fileName == nil ? [] : [remove] }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        targeted = !reading && Self.url(sender) != nil
        return targeted ? .copy : []
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { targeted = false }
    override func draggingEnded(_ sender: NSDraggingInfo) { targeted = false }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let url = Self.url(sender) else { return false }
        model.readFile(url)
        return true
    }
    private static func url(_ drag: NSDraggingInfo) -> URL? {
        (drag.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first
    }
}
