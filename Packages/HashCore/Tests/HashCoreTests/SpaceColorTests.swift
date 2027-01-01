import Foundation
import Testing
@testable import HashCore

struct SpaceColorTests {
    @Test func thereAreDiasEightInItsOrder() {
        #expect(SpaceColor.allCases.map(\.rawValue) == ["graphite", "green", "blue", "purple", "amber", "pink", "red", "orange"])
        #expect(SpaceColor.graphite.name == "Graphite")
    }

    @Test func graphiteIsTheUntintedFrame() {
        #expect(SpaceColor.graphite.ground(dark: true) == "#1C1C1C")
        #expect(SpaceColor.graphite.ground(dark: false) == "#F4F4F4")
    }

    @Test func aColourTintsTheFrameAndKeepsItReadable() {
        for color in SpaceColor.allCases where color != .graphite {
            #expect(color.ground(dark: true) != "#1C1C1C")
            #expect((HexColor.luminance(color.ground(dark: true)) ?? 1) < 0.25)
            #expect((HexColor.luminance(color.ground(dark: false)) ?? 0) > 0.8)
            #expect(color.theme.accent == color.hex)
        }
    }

    @Test func aThemeIsFlatFollowsMacOSAndIsRecognised() throws {
        for color in SpaceColor.allCases {
            let theme = color.theme
            #expect(theme.followsSystem)
            #expect(theme.resolved(systemDark: true).colors == [color.ground(dark: true), color.ground(dark: true)])
            #expect(theme.resolved(systemDark: false).colors == [color.ground(dark: false), color.ground(dark: false)])
            #expect(theme.resolved(systemDark: true).isDark && !theme.resolved(systemDark: false).isDark)
            // As sidebar.json has it after a restart.
            let read = try JSONDecoder().decode(SpaceTheme.self, from: JSONEncoder().encode(theme))
            #expect(SpaceColor(theme: read) == color)
        }
        #expect(SpaceColor(theme: SpaceTheme.presets[0]) == nil)
    }

    @Test func aNewProfileTakesTheFirstUnusedColour() {
        #expect(SpaceColor.forNewProfile(among: []) == .graphite)
        #expect(SpaceColor.forNewProfile(among: [.firstSpace]) == .green, "the first profile's badge is graphite")
        #expect(SpaceColor.forNewProfile(among: [SpaceColor.graphite.theme, SpaceColor.blue.theme]) == .green)
        #expect(SpaceColor.forNewProfile(among: SpaceColor.allCases.map(\.theme)) == .graphite)
    }
}
