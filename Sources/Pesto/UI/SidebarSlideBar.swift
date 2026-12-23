import AppKit
import PestoCore

/// Where a page bar's buttons are while the card slides over the sidebar (ShellView.animateSidebar).
struct SidebarSlideLead: Equatable {
    /// How much of the sidebar shows.
    let shown: CGFloat
    /// The card's left edge in the window with the sidebar hidden.
    let hiddenX: CGFloat

    /// Where the buttons after the sidebar button start in the bar: from beside it to `docked`, their place with the sidebar out.
    func lead(docked: CGFloat, gap: CGFloat = 0) -> CGFloat {
        CGFloat(SidebarMotion.lead(hidden: beside + Double(gap), docked: Double(docked), shown: Double(shown)))
    }

    /// Where the address may start: after the bar's last button, or by itself in a bar with none (`buttonsEnd` nil).
    func addressLead(buttonsEnd: CGFloat?, gap: CGFloat) -> CGFloat {
        CGFloat(SidebarMotion.addressLead(buttonsEnd: buttonsEnd.map(Double.init), beside: beside, gap: Double(gap), shown: Double(shown)))
    }

    /// The sidebar button's right edge in the bar with the sidebar hidden.
    private var beside: Double {
        PaneBar.toggleX(cardX: Double(hiddenX), width: Double(Self.toggleWidth)) + Double(Self.toggleWidth)
    }

    static let toggleWidth: CGFloat = 36
}

/// A bar that has the sidebar button while the sidebar is hidden: a page's toolbar, or the strip over a split.
@MainActor
protocol SidebarSlideBar: NSView {
    var sidebarSlide: SidebarSlideLead? { get set }
    /// The shell draws the button, still, over the sliding card; the bar keeps its own out of sight.
    var standInShowsToggle: Bool { get set }
    func makeStandInToggle() -> ToolbarGlyphButton?
    /// The shell draws the full-screen lights, over the sidebar and the bar both; the bar keeps its own out of sight.
    var shellDrawsLights: Bool { get set }
    var lightsDark: Bool { get }
}

extension PaneToolbarView: SidebarSlideBar {}
extension SplitStripView: SidebarSlideBar {}
