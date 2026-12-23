import PestoCore
import Testing

/// The Little Window's strip and its controls.
struct LittleChromeTonesTests {
    static func bytes(_ c: RGB) -> [Int] { [c.r, c.g, c.b].map { Int(($0 * 255).rounded()) } }
    static func contrast(_ a: RGB, _ b: RGB) -> Double { ColorContrast.contrast((a.r, a.g, a.b), (b.r, b.g, b.b)) }

    /// The dialogs' graphite, white in Light, and their grey button: it was Little Arc's purple and navy.
    @Test(.bug(id: "bug-2280"), .bug(id: "bug-1178"), arguments: [true, false])
    func theStripIsTheDialogsCard(dark: Bool) {
        let tones = LittleChromeTones(dark: dark), palette = DialogPalette(dark: dark)
        #expect(Self.bytes(tones.strip) == (dark ? [0x1F, 0x20, 0x22] : [255, 255, 255]))
        #expect(tones.light == !dark)
        #expect(tones.button == palette.button(.grey).rest && tones.buttonHover == palette.button(.grey).hover)
    }

    /// Words reach 4.5:1 and the icons and the padlock 3:1, on the strip and on what lies under them while hovered.
    @Test(.bug(id: "bug-2280"), .bug(id: "bug-330"), arguments: [true, false])
    func everythingReadsOnTheStrip(dark: Bool) {
        let t = LittleChromeTones(dark: dark), strip = t.strip
        #expect(Self.contrast(t.text, strip) >= 4.5 && Self.contrast(t.text, t.addressHover.over(strip)) >= 4.5)
        #expect(Self.contrast(t.text, t.chipHover.over(strip)) >= 4.5)
        #expect(Self.contrast(t.buttonText, t.button.over(strip)) >= 4.5 && Self.contrast(t.buttonText, t.buttonHover.over(strip)) >= 4.5)
        #expect(Self.contrast(t.keyText, t.key.over(t.buttonHover.over(strip))) >= 4.5)
        #expect(Self.contrast(t.icon, t.iconHover.over(strip)) >= 3)
        #expect(Self.contrast(t.padlock, strip) >= 3)
    }
}
