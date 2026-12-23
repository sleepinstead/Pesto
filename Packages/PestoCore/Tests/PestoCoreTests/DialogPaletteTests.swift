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
                for words in [p.title, p.body, p.faint, p.link, p.error] { #expect(contrast(words, ground) >= 4.5, "\(hex(words)) on \(hex(ground))") }
            }
        }
    }

    @Test func aCardIsALittleSeeThrough() {
        for p in [DialogPalette.dark, .light] { #expect((0.7...0.85).contains(p.glass.opacity)) }
    }

    @Test(arguments: [DialogPalette.dark, .light])
    func aButtonsTitleReadsInEachState(_ p: DialogPalette) {
        for kind in PestoHue.allCases.map(ButtonKind.hue) + [.grey, .greyRed] {
            let c = p.button(kind)
            for card in grounds(p) {
                for fill in [c.rest, c.hover, c.press].map({ $0.over(card) }) { #expect(contrast(c.label, fill) >= 4.5, "\(kind) on \(hex(fill))") }
            }
        }
    }

    @Test func aButtonIsFlatAndAnswersThePointer() {
        let blue = DialogPalette.dark.button(.hue(.blue))
        #expect(blue.fill(hovered: false, pressed: false) == .init(PestoHue.blue.rest))
        #expect(blue.fill(hovered: true, pressed: false) == .init(PestoHue.blue.hover))
        #expect(blue.fill(hovered: true, pressed: true) == .init(PestoHue.blue.press))
        #expect(DialogPalette.dark.button(.quiet).rest.opacity == 0)
        let off = DialogPalette.dark.offButton
        #expect(off.rest == off.hover && off.rest == off.press)
    }

    /// The command bar shows more of the page than a dialog, and its addresses still read over a white page or a black one
    /// (the grounds measured on screen, 23 Dec 2026).
    @Test(arguments: [DialogPalette.dark, .light])
    func theCommandBarLetsThePageThroughAndReads(p: DialogPalette) {
        #expect(p.barGlass.opacity < p.glass.opacity)
        for ground in [p.card, RGB(hex: p.isDark ? 0x424244 : 0xDDDDDD)] {
            let words = ButtonColors.Fill(p.ink, p.barQuietOpacity).over(ground)
            #expect(contrast(words, ground) >= 4.5, "\(hex(words)) on \(hex(ground))")
        }
    }
}
