import PestoCore
import Foundation
import Testing

/// What closed theme and window-chrome issues shipped, where no older test pinned it: a theme's
/// saved wheel (bug-632), the tooltip tones on a reporter's space (bug-152) and the
/// edge-to-edge setting (bug-24).
struct ShippedThemesTests {
    /// The wheel is saved with two or three colours and read back; one colour saves none, and a wheel this Pesto doesn't
    /// know is dropped, not the theme (bug-632).
    @Test(.bug(id: "bug-632"))
    func wheelIsSaved() throws {
        let three = SpaceThemeVariants.theme(key: ["#F25E6B", "#01E497", "#4FADE6"], intensity: 0.8, noise: 0, appearance: "light", wheel: .complimentary)
        let saved = try JSONDecoder().decode(SpaceTheme.self, from: JSONEncoder().encode(three))
        #expect(saved.wheel == .complimentary && saved == three)
        let threeJSON = String(decoding: try JSONEncoder().encode(three), as: UTF8.self)
        #expect(threeJSON.contains("\"wheel\":\"complimentary\""))
        let one = SpaceThemeVariants.theme(key: ["#F25E6B"], intensity: 0.8, noise: 0, appearance: "light", wheel: .complimentary)
        let oneJSON = String(decoding: try JSONEncoder().encode(one), as: UTF8.self)
        #expect(one.wheel == nil && !oneJSON.contains("wheel"))
        let odd = ##"{"colors":["#F25E6B","#01E4DB"],"intensity":0.8,"noise":0,"appearance":"light","key":["#F25E6B","#01E4DB"],"wheel":"triad"}"##
        let read = try JSONDecoder().decode(SpaceTheme.self, from: Data(odd.utf8))
        #expect(read.wheel == nil && read.key?.count == 2)
    }

    /// One colour picked in Light is saved as a solid theme, the same shape an Arc `single`
    /// (`blendedSingleColor`) import has: the colour twice, flat, as its own accent (bug-170).
    @Test(.bug(id: "bug-170"),
          arguments: ThemeSwatches.all.filter { $0.count == 1 })
    func oneColourIsSavedLikeAnArcSingleImport(swatch: [String]) {
        let hex = swatch[0]
        // A colour too dark for a light theme is lifted to Arc's default light half (editorHalves).
        guard !SpaceTheme(colors: [hex, hex], intensity: 1, noise: 0, appearance: "auto").isDark else { return }
        let theme = SpaceThemeVariants.theme(key: swatch, intensity: 0.8, noise: 0, appearance: "light")
        var imported = SpaceTheme(colors: [hex, hex], intensity: 0.8, noise: 0, appearance: "light", accent: hex, solid: true)
        imported.key = swatch
        #expect(theme == imported)
    }

    /// Every tip in a window takes the focused space's tones, rebuilt from the space's colour
    /// (bug-152). For the reporter's CloudDev space (#F25E6B) they land within 4/255 of the token
    /// table Arc stores for it (fill 55,0,10, title 244,217,222, profile pill 241,204,211), which
    /// ThemeTonesTests checks from Arc's own shadedDark; here it comes from the theme alone.
    @Test(.bug(id: "bug-152"))
    func cloudDevTipTakesArcsTones() {
        let cloudDev = SpaceThemeVariants.theme(key: ["#F25E6B"], intensity: 0.8, noise: 0, appearance: "auto").resolved(systemDark: false)
        let tones = TooltipTones(theme: cloudDev)
        func near(_ c: RGB, _ e: (Double, Double, Double)) -> Bool {
            abs(c.r * 255 - e.0) <= 4 && abs(c.g * 255 - e.1) <= 4 && abs(c.b * 255 - e.2) <= 4
        }
        #expect(near(tones.fill, (55, 0, 10)))
        #expect(near(tones.title, (244, 217, 222)))
        #expect(near(tones.badge, (241, 204, 211)))
        // Not Little Arc's fixed navy: a blue space's tip is another colour.
        let blue = TooltipTones(theme: SpaceThemeVariants.theme(key: ["#6CBAD9"], intensity: 0.8, noise: 0, appearance: "light"))
        #expect(blue.fill != tones.fill)
    }

    /// Settings ▸ Tabs ▸ "Pages fill the window edge to edge" is off unless chosen, also in a
    /// settings.json from before it existed, and survives a save (bug-24).
    @Test(.bug(id: "bug-24"))
    func edgeToEdgeIsOffUnlessChosen() throws {
        #expect(!AppSettings().edgeToEdgeContent)
        let decode = { (json: String) in try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8)) }
        #expect(try !decode("{}").edgeToEdgeContent)
        #expect(try decode(#"{"edgeToEdgeContent": true}"#).edgeToEdgeContent)
        var settings = AppSettings()
        settings.edgeToEdgeContent = true
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)).edgeToEdgeContent)
    }

    /// The tab switcher's selected card and the developer bar take their colour from the half macOS shows: on a dark
    /// Mac a fresh install's first space (Auto, Sky over Graphite) gave Sky's pale blue, so ⌃Tab's card was a strong
    /// blue under a Graphite sidebar (tab-switcher-split's snapshot, 12 Dec 2026).
    @Test func accentsComeFromTheHalfMacOSShows() {
        let first = SpaceTheme.firstSpace
        #expect(first.accentSource(systemDark: true) == "#1E1F24", "Graphite while macOS is dark")
        #expect(first.accentSource(systemDark: false) == "#DCEBFF", "Sky while it is light")
        var accented = SpaceTheme(light: SpaceTheme(colors: ["#FFFFFF"], intensity: 1, noise: 0, appearance: "light", accent: "#FF0000"),
                                  dark: SpaceTheme(colors: ["#000000"], intensity: 1, noise: 0, appearance: "dark", accent: "#00FF00"))
        #expect(accented.accentSource(systemDark: true) == "#00FF00" && accented.accentSource(systemDark: false) == "#FF0000")
        accented.dark = nil
        #expect(accented.accentSource(systemDark: true) == "#FF0000", "one set of colours keeps its accent on both sides")
        let light = SpaceTheme(colors: ["#123456", "#FFFFFF"], intensity: 1, noise: 0, appearance: "light")
        #expect(light.accentSource(systemDark: true) == "#123456", "a Light theme as it is")
    }
}
