import Foundation
public enum CardFill {
    /// - Parameters:
    ///   - edgeToEdge: Settings ▸ "Pages fill the window edge to edge" (bug-24), which only fills a window outside macOS fullscreen.
    ///   - fullScreen: the window is in macOS full screen (not a page's element full screen).
    ///   - sidebarShown: the sidebar is docked beside the page. The floating sidebar doesn't count:
    ///     it hovers over the page and the card stays where it is.
    public static func fillsWindow(edgeToEdge: Bool, fullScreen: Bool, sidebarShown: Bool) -> Bool {
        edgeToEdge && !fullScreen
    }
    public static func cornerRadius(edgeToEdge: Bool, roundedCorners: Bool, fullScreen: Bool, sidebarShown: Bool,
                                    radius: Double) -> Double {
        if edgeToEdge && !fullScreen { return roundedCorners ? radius : 0 }
        return radius
    }
}
