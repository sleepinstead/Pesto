import AppKit
import PestoCore
@testable import Pesto

@main struct PestoMaterialTest {
    @MainActor static func main() {
        for (color, appearance) in [("#1A1A1A", "dark"), ("#1C1C1C", "dark"), ("#F0F0F0", "light")] {
            for count in [1, 2] {
                let theme = SpaceTheme(colors: Array(repeating: color, count: count), intensity: 1, noise: 0.05, appearance: appearance, solid: true)
                var reference: NSColor?
                for active in [true, false] {
                    let palette = theme.palette.shown(windowActive: active)
                    precondition(palette.flatFrame && palette.noise == 0)
                    for sample in SpaceBackground.samples(palette) {
                        if reference == nil { reference = sample }
                        precondition(sample.alphaComponent == 1 && sample == reference)
                    }
                    precondition(SpaceBackground.overlaySamples(palette).allSatisfy { $0.alphaComponent == 0 })
                }
            }
        }
        // The menu bar is built twice at launch. One Notes menu under both File menus stopped Pesto as it opened.
        let notes = NotesMenu(app: nil)
        for _ in 0..<2 { NSMenu(title: "File").addItem(withTitle: "Notes", action: nil, keyEquivalent: "").submenu = notes.newMenu() }
        // A note's text stays between its margins as the page narrows and widens (a split, Focus Mode).
        let page = NotePageView(document: NoteDocument(id: UUID()), frame: NSRect(x: 0, y: 0, width: 1096, height: 800))
        for width in [1096, 545, 1371, 300] as [CGFloat] {
            page.setFrameSize(NSSize(width: width, height: 800))
            page.needsLayout = true
            page.layoutSubtreeIfNeeded()
            let margin = Note.sideMargin(pageWidth: width, scale: 1)
            precondition(page.textColumn == margin...(width - margin), "\(width): \(page.textColumn)")
        }
        print("Window and sidebar fills match in light and dark solid spaces across focus changes.")
    }
}
