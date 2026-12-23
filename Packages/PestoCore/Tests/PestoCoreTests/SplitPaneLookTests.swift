import PestoCore
import Testing

/// The space between split panes: the gap follows the page margin (bug-1521), and Dia's look (1.62), a hairline round each
/// pane and nothing in the gap until the pointer is over it.
struct SplitPaneLookTests {
    /// Arc's 10 pt gap at Arc's 10 pt margin, so nobody's split changes at the default.
    @Test(.bug(id: "bug-1521"))
    func arcsGapAtArcsMargin() {
        #expect(PageMargin.splitGap(margin: PageMargin.arc, fillsWindow: false) == 10)
        #expect(Double(SplitPaneLayout.Constants.gap) == PageMargin.splitGap(margin: PageMargin.arc, fillsWindow: false))
    }

    /// A thinner margin thins the gap with it, down to room for the pill: at 2 pt it was a 10 pt pillar.
    @Test(.bug(id: "bug-1521"), arguments: [(9.0, 9.0), (7, 7), (6, 6), (5, 5), (4, 5), (2, 5), (1, 5)])
    func theGapFollowsTheMargin(margin: Double, gap: Double) {
        #expect(PageMargin.splitGap(margin: margin, fillsWindow: false) == gap)
    }

    /// Edge to edge (and full screen with the sidebar hidden) the pages fill the window; the gap is the slimmest.
    @Test(.bug(id: "bug-1521"), arguments: [1.0, 5, 10])
    func edgeToEdgeTakesTheSlimmestGap(margin: Double) {
        #expect(PageMargin.splitGap(margin: margin, fillsWindow: true) == PageMargin.splitGapMinimum)
    }

    /// The pill fits the slimmest gap with room either side.
    @Test(.bug(id: "bug-1521"))
    func thePillFitsTheSlimmestGap() {
        #expect(SplitPaneLook.pillThickness + 3 <= PageMargin.splitGapMinimum)
        #expect(SplitPaneLook.pillThickness == 2 && SplitPaneLook.pillLength == 24)
    }

    /// Dia's gap shows nothing at rest; the pill comes with the pointer, on light and dark spaces.
    @Test(arguments: [false, true])
    func thePillShowsHovered(dark: Bool) {
        #expect(SplitPaneLook.pillWhite(darkSpace: dark, hovered: false) == 0)
        #expect(SplitPaneLook.pillWhite(darkSpace: dark, hovered: true) >= 0.4)
    }

    /// Every pane has a half-point hairline, the same with and without the focus: #2D2D2D over a black page in Dia.
    @Test func thePanesHaveAHairline() {
        #expect(SplitPaneLook.borderWidth == 0.5)
        let dark = SplitPaneLook.border(darkSpace: true), light = SplitPaneLook.border(darkSpace: false)
        #expect((dark.white * dark.alpha * 255).rounded() == Double(0x2D) + 1)
        #expect(light.white == 0 && light.alpha < dark.alpha)
    }
}
