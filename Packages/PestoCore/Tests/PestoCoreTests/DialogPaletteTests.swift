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
        #expect(luminance(light.button(.grey).rest.color) > 0.7)
    }

    @Test(arguments: [DialogPalette.dark, .light])
    func wordsReadOnTheCardAndInAField(_ p: DialogPalette) {
        for ground in [p.card, p.fieldFill, p.settingsList] {
            for words in [p.title, p.body, p.faint, p.link, p.error] { #expect(contrast(words, ground) >= 4.5, "\(hex(words)) on \(hex(ground))") }
        }
    }

    @Test(arguments: [DialogPalette.dark, .light])
    func aButtonsTitleReadsInEachState(_ p: DialogPalette) {
        for kind in PestoHue.allCases.map(ButtonKind.hue) + [.grey, .greyRed] {
            let c = p.button(kind)
            for fill in [c.rest, c.hover, c.press] { #expect(contrast(c.label, fill.color) >= 4.5, "\(kind) on \(hex(fill.color))") }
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
}
