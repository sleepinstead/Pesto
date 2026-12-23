import Testing
@testable import PestoCore

struct DialogPaletteTests {
    private func hex(_ c: RGB) -> String {
        String(format: "#%02X%02X%02X", Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded()))
    }
    private func luminance(_ c: RGB) -> Double { 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b }

    /// Dia's Create Profile dialog, 2x screenshot, 22 Dec 2026.
    @Test func inDarkModeTheCardIsDias() {
        let dark = DialogPalette.dark
        #expect(hex(dark.card) == "#1C1C1C")
        #expect(hex(dark.cardEdge) == "#464646")
        #expect(hex(dark.secondaryFill) == "#2F2F2F")
        #expect(hex(dark.fieldFill) == "#333333")
        #expect(hex(dark.accentDisabled) == "#E2E2E2")
        #expect(hex(dark.accentLabelDisabled) == "#6A6A6A")
        #expect(dark == DialogPalette(dark: true) && dark.isDark)
    }

    /// Light mode's card is light with dark text; the sheet used to stay dark there.
    @Test(.bug(id: "bug-990"))
    func inLightModeTheCardIsLight() {
        let light = DialogPalette.light
        #expect(luminance(light.card) > 0.9)
        #expect(luminance(light.title) < 0.15 && luminance(light.label) < 0.15 && luminance(light.body) < 0.4)
        #expect(luminance(light.secondaryFill) > 0.8)
    }

    /// In both appearances the default button is the one that stands out, and every title reads on its fill.
    @Test func buttonsReadOnTheirFills() {
        for p in [DialogPalette.dark, .light] {
            #expect(abs(luminance(p.accentFill) - luminance(p.card)) > 0.6)
            #expect(abs(luminance(p.accentFill) - luminance(p.accentLabel)) > 0.6)
            #expect(abs(luminance(p.secondaryFill) - luminance(p.label)) > 0.6)
            #expect(abs(luminance(p.fieldFill) - luminance(p.fieldText)) > 0.6)
        }
        #expect(DialogPalette.dark.destructiveFill == DialogPalette.light.destructiveFill)
    }

    /// The install sheet's arrow and its "It can:" box are mixes of the ink over the card (bug-998).
    @Test(.bug(id: "bug-998"))
    func theInstallSheetsArrowAndBoxAreMixesOfTheInk() {
        for p in [DialogPalette.dark, .light] {
            #expect(p.arrow == p.card.mixed(with: p.title, 0.28))
            #expect(p.listFill == p.card.mixed(with: p.title, 0.05))
        }
        #expect(hex(DialogPalette.dark.listFill) == "#272727")
    }
}
