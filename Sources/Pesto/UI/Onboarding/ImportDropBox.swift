import AppKit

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

/// Where the exported file goes: dropped, or picked.
class ImportDropBox: PressView {
    let model: ImportFlowModel
    let remove: FlatButton
    private(set) var targeted = false { didSet { if targeted != oldValue { needsDisplay = true } } }
    private(set) var fileName: String?, words = "", error: String?, reading = false

    init(_ model: ImportFlowModel) {
        self.model = model
        remove = FlatButton("Remove") { model.clearFile() }
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL])
        addSubview(remove)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var ringCorner: CGFloat { 28 }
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
    private var inset: CGFloat { 24 }
    override func layout() {
        super.layout()
        let size = remove.intrinsicContentSize
        remove.frame = NSRect(x: bounds.width - inset - size.width, y: (bounds.midY - size.height / 2).rounded(), width: size.width, height: size.height)
    }
    override func draw(_ dirtyRect: NSRect) {
        if let fileName {
            Draw.box(bounds, corner: ringCorner, SettingsPalette.card)
            Draw.edge(bounds, corner: ringCorner, SettingsPalette.hairline)
            Draw.tile("doc.fill", SettingsRow.Tile.Color.green.nsColor, .white, in: NSRect(x: inset, y: bounds.midY - 18, width: 36, height: 36))
            let width = remove.frame.minX - 10 - inset - 48
            Draw.text(fileName, .systemFont(ofSize: 13, weight: .medium), SettingsPalette.title, in: NSRect(x: inset + 48, y: bounds.midY - 17, width: width, height: 18))
            Draw.text(words, .systemFont(ofSize: 12), SettingsPalette.faint, in: NSRect(x: inset + 48, y: bounds.midY + 1, width: width, height: 16))
            return
        }
        Draw.box(bounds, corner: ringCorner, NSColor(hex: "#F7F8F9"))
        if hovered || targeted { Draw.box(bounds, corner: ringCorner, targeted ? SettingsPalette.chosenRow : SettingsPalette.hoveredRow) }
        let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75), xRadius: ringCorner - 0.75, yRadius: ringCorner - 0.75)
        edge.lineWidth = 2
        edge.setLineDash([7, 6], count: 2, phase: 0)
        (targeted ? SettingsPalette.main : SettingsPalette.switchOff).setStroke()
        edge.stroke()
        let top = bounds.midY - (error == nil ? 25 : 33) * 1.2
        Draw.symbol("square.and.arrow.down", 24, .medium, SettingsPalette.body, in: NSRect(x: 0, y: top, width: bounds.width, height: 28))
        let font = NSFont.systemFont(ofSize: 17, weight: .medium), line = NSRect(x: 0, y: top + 38, width: bounds.width, height: 24)
        if reading { return Draw.text("Reading…", font, SettingsPalette.title, in: line, alignment: .center) }
        let lead = "Drop the file here, or ", link = "choose it", width = Draw.width(lead, font), all = width + Draw.width(link, font), x = (bounds.width - all) / 2
        Draw.text(lead, font, SettingsPalette.title, in: NSRect(x: x, y: line.minY, width: width + 4, height: line.height))
        Draw.text(link, font, SettingsPalette.main, in: NSRect(x: x + width, y: line.minY, width: all - width + 4, height: line.height))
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

/// The import's: white, with what goes in it at the left and its button at the right.
final class ImportFileBox: ImportDropBox {
    private let choose: FlatButton
    private let expects: String

    override init(_ model: ImportFlowModel) {
        choose = FlatButton("Choose File") { ImportFile.choose(for: model) }
        expects = model.source?.kind == .safari ? "The file Safari made" : "An HTML file with your bookmarks"
        super.init(model)
        frame = NSRect(x: 390, y: 270, width: 500, height: 160)
        addSubview(choose)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var ringCorner: CGFloat { 22 }
    override func refresh() {
        super.refresh()
        choose.isHidden = fileName != nil
        choose.isEnabled = !reading
    }
    override func layout() {
        super.layout()
        for button in [choose, remove] {
            let size = button.intrinsicContentSize
            button.frame = NSRect(x: bounds.width - 28 - size.width, y: (bounds.midY - size.height / 2).rounded(), width: size.width, height: size.height)
        }
    }
    override func draw(_ dirtyRect: NSRect) {
        Draw.box(bounds, corner: ringCorner, .white)
        let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: ringCorner - 1, yRadius: ringCorner - 1)
        edge.lineWidth = 2
        if fileName == nil, !targeted { edge.setLineDash([7, 6], count: 2, phase: 0) }
        (targeted ? SetupArt.ink : SetupArt.shade(0.26)).setStroke()
        edge.stroke()
        let sheet = NSRect(x: 30, y: 53, width: 54, height: 54)
        SetupArt.fill("M13 1.500h19L47.500 17v29.500a6 6 0 0 1-6 6H13a6 6 0 0 1-6-6v-39a6 6 0 0 1 6-6z", .white, in: sheet, side: 54)
        SetupArt.stroke("M13 1.500h19L47.500 17v29.500a6 6 0 0 1-6 6H13a6 6 0 0 1-6-6v-39a6 6 0 0 1 6-6zM32 1.500V13a4 4 0 0 0 4 4h11.500", 2, NSColor(hex: "#C9CCD3"), in: sheet, side: 54)
        SetupArt.stroke("M27 25v15M20.500 34l6.500 6.500 6.500-6.500", 4, NSColor(hex: "#2F7DE1"), in: sheet, side: 54)
        let width = (fileName == nil ? choose : remove).frame.minX - 108
        Draw.text(fileName ?? (reading ? "Reading…" : "Drop the file here"), .systemFont(ofSize: 17, weight: SetupArt.strong), SetupArt.ink, in: NSRect(x: 96, y: 54, width: width, height: 24))
        Draw.text(error ?? (fileName == nil ? expects : words), .systemFont(ofSize: 14.5), error == nil ? SetupArt.quiet : SettingsPalette.error, in: NSRect(x: 96, y: 79, width: width, height: 24))
    }
}
