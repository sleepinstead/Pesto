import CoreGraphics
import Testing
@testable import PestoCore

struct DialogPaletteTests {
    private func hex(_ c: RGB) -> String {
        String(format: "#%02X%02X%02X", Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded()))
    }
    private func luminance(_ c: RGB) -> Double { ColorContrast.luminance((c.r, c.g, c.b)) }
    /// WCAG's contrast: 4.5 is the least for text of this size.
    private func contrast(_ a: RGB, _ b: RGB) -> Double {
        ColorContrast.contrast((a.r, a.g, a.b), (b.r, b.g, b.b))
    }

    @Test func theCardIsGraphiteInTheDarkAndWhiteInTheLight() {
        #expect(hex(DialogPalette.dark.card) == "#1F2022")
        #expect(hex(DialogPalette.light.card) == "#FFFFFF")
        #expect(DialogPalette.dark == DialogPalette(dark: true) && DialogPalette.dark.isDark && !DialogPalette.light.isDark)
    }

    /// Light mode's card is light with dark text; the sheet used to stay dark there.
    @Test(.bug(id: "bug-990"))
    func inLightModeTheCardIsLight() {
        let light = DialogPalette.light
        #expect(luminance(light.card) > 0.9)
        #expect(luminance(light.title) < 0.05 && luminance(light.body) < 0.2)
        #expect(luminance(light.button(.grey).rest.over(light.card)) > 0.7)
    }

    /// The card alone, and what its glass comes to at worst, measured on macOS 15: on a white page in the dark and on a
    /// black one in the light.
    private func grounds(_ p: DialogPalette) -> [RGB] { [p.card, RGB(hex: p.isDark ? 0x323234 : 0xEEEEEE)] }

    @Test(arguments: [DialogPalette.dark, .light])
    func wordsReadOnTheCardAndInAField(_ p: DialogPalette) {
        for card in grounds(p) {
            for ground in [card, p.box.over(card), p.settingsList.over(card)] {
                for words in [p.title, p.body, p.faint, p.main, p.error] { #expect(contrast(words, ground) >= 4.5, "\(hex(words)) on \(hex(ground))") }
            }
        }
    }

    /// A dialog's field is let into the card: darker than it, with its words and its placeholder as easy to read.
    @Test(arguments: [DialogPalette.dark, .light])
    func aFieldIsLetIntoTheCard(_ p: DialogPalette) {
        for card in grounds(p) {
            let well = p.well.over(card)
            #expect(luminance(well) < luminance(card))
            for words in [p.title, p.body, p.wellPlaceholder] { #expect(contrast(words, well) >= 4.5, "\(hex(words)) on \(hex(well))") }
        }
    }

    /// Only a hint of the page: at 0.72 and 0.80 a colourful one was too strong (the owner, 25 Dec 2026).
    @Test func aCardIsALittleSeeThrough() {
        for p in [DialogPalette.dark, .light] { #expect((0.85...0.95).contains(p.glass.opacity)) }
    }

    @Test(arguments: [DialogPalette.dark, .light])
    func aButtonsTitleReadsInEachState(_ p: DialogPalette) {
        for kind in [ButtonKind.main, .grey, .quiet, .red] {
            let c = p.button(kind)
            for card in grounds(p) {
                for fill in [c.rest, c.hover, c.press].map({ $0.over(card) }) {
                    #expect(contrast(c.label, fill) >= 4.5, "\(kind) on \(hex(fill))")
                    #expect(contrast(c.keyLabel, fill) >= 3, "\(kind)'s key on \(hex(fill))")
                }
            }
        }
    }

    @Test func aButtonIsFlatAndAnswersThePointer() {
        for p in [DialogPalette.dark, .light] {
            for c in [p.button(.main), p.button(.red)] {
                #expect(c.fill(hovered: false, pressed: false) == c.rest && c.fill(hovered: true, pressed: false) == c.hover && c.fill(hovered: true, pressed: true) == c.press)
                #expect(c.rest != c.hover && c.hover != c.press && c.rest != c.press)
            }
        }
        #expect(DialogPalette.dark.button(.quiet).rest.opacity == 0)
        let off = DialogPalette.dark.offButton(.small)
        #expect(off.rest == off.hover && off.rest == off.press)
        // A dialog's says what is still missing, so its words stay readable.
        for p in [DialogPalette.dark, .light] { #expect(contrast(p.offButton(.dialog).label, p.offButton(.dialog).rest.over(p.card)) >= 4.5) }
    }

    /// Ink: the main button is white in the dark and black in the light, and red only deletes. No other colour is a button's.
    @Test func theMainButtonIsInkAndRedDeletes() {
        let dark = DialogPalette.dark.button(.main), light = DialogPalette.light.button(.main)
        #expect(hex(dark.rest.color) == "#F5F6F7" && hex(dark.label) == "#17181A")
        #expect(hex(light.rest.color) == "#1A1B1E" && hex(light.label) == "#FFFFFF")
        for p in [DialogPalette.dark, .light] {
            #expect(p.button(.main).rest == .init(p.main) && p.button(.main).label == p.mainInk)
            #expect(p.button(.red).rest.color.r > 0.8 && p.button(.red).rest.color.g < 0.25 && p.button(.red).label == .white)
            for kind in [ButtonKind.grey, .quiet] { #expect(p.button(kind).rest.color == p.ink && p.button(kind).label == p.title) }
        }
    }

    /// Dialogs are grey, black and white: what a dialog is about stands on the grey button's square.
    @Test(arguments: [DialogPalette.dark, .light])
    func aTileIsGreyAndItsGlyphReads(_ p: DialogPalette) {
        #expect(p.tile.fill == p.button(.grey).rest && p.tile.glyph == p.title)
        #expect(contrast(p.tile.glyph, p.tile.fill.over(p.card)) >= 4.5)
    }

    /// Four equal corners at rest, fully round under the pointer.
    @Test func aButtonsCornersFollowItsSize() {
        let sizes = [ButtonSize.dialog, .large, .medium, .small, .toast]
        #expect(sizes.map(\.corner) == [10, 10, 9, 7, 8])
        #expect(sizes.map(\.hoverCorner) == [22, 20, 16, 13, 13])
        for size in sizes {
            #expect(ButtonMotion.corner(of: size, hover: 0) == size.corner && ButtonMotion.corner(of: size, hover: 1) == size.hoverCorner)
            // The spring goes a little past round, which no box can draw.
            #expect(ButtonMotion.corner(of: size, hover: 1.1) == size.hoverCorner && ButtonMotion.corner(of: size, hover: -0.1) < size.corner)
        }
    }

    @Test func aGlyphsBoxStaysARoundedSquare() {
        #expect([32, 26, 22, 18, 12].map { ButtonSize.corner(height: $0) } == [10, 9, 7, 6, 4])
    }

    /// Back, Forward and Reload are 35.5 pt wide and 28 tall, and lit up as wide boxes.
    @Test func aGlyphLightsUpInASquare() {
        #expect(ButtonSize.hoverBox(in: CGSize(width: 35.5, height: 28)) == CGRect(x: 3.75, y: 0, width: 28, height: 28))
        #expect(ButtonSize.hoverBox(in: CGSize(width: 26, height: 28)) == CGRect(x: 0, y: 1, width: 26, height: 26))
    }

    /// A menu shows more of the page than a dialog, and its quiet words, the solid command bar's too, still read over a white
    /// page or a black one (the grounds measured on screen, 23 Dec 2026).
    @Test(arguments: [DialogPalette.dark, .light])
    func aMenuLetsThePageThroughAndReads(p: DialogPalette) {
        #expect(p.menuGlass.opacity < p.glass.opacity)
        for ground in [p.card, RGB(hex: p.isDark ? 0x424244 : 0xDDDDDD)] {
            let words = ButtonColors.Fill(p.ink, p.barQuietOpacity).over(ground)
            #expect(contrast(words, ground) >= 4.5, "\(hex(words)) on \(hex(ground))")
        }
    }
}
