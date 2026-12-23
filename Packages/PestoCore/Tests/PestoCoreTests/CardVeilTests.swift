import PestoCore
import Testing

/// The veil over the space's colour on a card with no page in it, as Dia draws it (Arc's on a light one).
struct CardVeilTests {
    /// A window with no tab shows a white card in Arc. Pesto drew no card there at all.
    @Test(.bug(id: "bug-483"))
    func aWindowWithNoTabShowsAWhiteCard() {
        #expect(CardVeil.white(noTab: true, dark: false) == 0.65)
        #expect(CardVeil.white(noTab: true, dark: true) == 0.10)
    }

    /// An empty pane (a tab whose page isn't there) keeps its fainter veil.
    @Test(.bug(id: "bug-483"))
    func anEmptyPaneKeepsItsFaintVeil() {
        #expect(CardVeil.white(noTab: false, dark: false) == 0.2)
        // Dia's #272727 on #1C1C1C.
        #expect(CardVeil.white(noTab: false, dark: true) == 0.048)
    }

    /// The card follows the space's appearance: nearly white on Light whatever the theme, a shade darker than the window
    /// on Dark, also over a light theme. Pesto drew the light theme's white card on a dark Mac (bug-669).
    @Test(.bug(id: "bug-669"))
    func aWindowWithNoTabFollowsTheAppearance() {
        #expect(CardVeil.noTabCard(light: true) == 0.65)
        #expect(CardVeil.noTabCard(light: false) == CardVeil.darkNoTab)
    }

    /// Dia 1.62: the empty page and its bar are #171717 on a #1C1C1C window, darker than it and not lighter.
    @Test func theEmptyCardIsDiasOnDark() {
        let ink = CardVeil.ink(CardVeil.noTabCard(light: false))
        #expect(ink.white == 0)
        #expect((Double(0x1C) * (1 - ink.alpha)).rounded() == Double(0x17))
    }

    /// One number says white or black, so a swipe between a light and a dark space runs through no veil.
    @Test func aNegativeVeilIsBlack() {
        #expect(CardVeil.ink(0.65) == (1, 0.65))
        #expect(CardVeil.ink(-0.18) == (0, 0.18))
        #expect(CardVeil.ink(0).alpha == 0)
    }
}
