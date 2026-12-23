import Foundation

/// The bar across the top of a page's card (its address and buttons), alone or in each pane of a split.
public enum PaneBar {
    /// Pesto keeps the separator inside the 42-point toolbar.
    public static let height: Double = 42
    /// The developer bar takes the same room, so the page stays put when a site turns Developer Mode on.
    public static let developerHeight: Double = height

    /// The middle of the sidebar button, from the window's edge: the same in the sidebar's row and, with the sidebar hidden,
    /// in the page's bar, so it stands still while the sidebar comes and goes (Dia).
    public static let toggleCentre: Double = 99

    /// Where a sidebar button `width` wide starts in a bar whose card starts at `cardX` in the window.
    public static func toggleX(cardX: Double, width: Double) -> Double { toggleCentre - width / 2 - cardX }

    public static func windowControlsInset(fullscreen: Bool, split: Bool, sidebarShown: Bool) -> Double {
        split || sidebarShown ? 0 : 73
    }
}
