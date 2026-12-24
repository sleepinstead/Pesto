import CoreGraphics
import Foundation

/// The download indicator over the sidebar's downloads button (Arc 1.175's DownloadProgressBadge in BaseHomeComponents,
/// bug-1172). Measured on the reporter's recording of Arc (2x, a 5 GB download, a light space): while the download runs
/// Arc shows the badge alone where the file lands later, a pale disc (#E5E9FC) about 19 pt across under a 2 pt ring
/// in Arc's blue (#2A2EFF) on a faint track of the same blue, with a blue ↓ inside; the same on the Library's dark
/// Downloads page, where it stands in a running download's row for the file's picture. Pesto drew the file's white
/// document on the bin with a 16 pt grey ring on its corner, and the file type's icon in the row.
///
/// A click anywhere on the indicator opens the downloads panel. Pesto's file opened a Finder window, which Arc's
/// indicator never does.
public enum DownloadBin {
    public static let badgeSize: CGFloat = 20
    /// The same badge standing in for a running download's picture on Library ▸ Downloads, about 24 pt there.
    public static let rowBadgeSize: CGFloat = 24
    public static let ringWidth: CGFloat = 2
    /// The ring, its track (faint) and the arrow.
    public static let ink = RGB(0x2A / 255.0, 0x2E / 255.0, 0xFF / 255.0)
    public static let disc = RGB(0xE5 / 255.0, 0xE9 / 255.0, 0xFC / 255.0)
    public static let trackOpacity: CGFloat = 0.3

    /// Where hovering the Library button opens the downloads list, in the button's coordinates (bug-1718): the button, and
    /// the bin hanging over its corner once the bin has a file, as a click there opens the Library (bug-491). Without a file
    /// the bin's part over the next button leaves that button alone. One rectangle, for the button's tracking area.
    public static func hoverArea(button: CGRect, bin: CGRect?, binHasFile: Bool) -> CGRect {
        guard binHasFile, let bin, !bin.isEmpty else { return button }
        return button.union(bin)
    }

    /// The file shows on the bin once its download has stopped running; until then the badge stands in its place.
    public static func showsFile(running: Bool) -> Bool { !running }

    /// Whether the badge marks a download that finished with a check before it goes. Arc's doesn't (bug-1747): the badge
    /// fades as the file lands on the bin, finished or not. Pesto popped a check in for 1.2 s.
    public static func marksFinish(finished: Bool) -> Bool { false }

    /// Whether a download has its place, and is listed. With "Ask Where to Save Each File" it waits for the save panel's
    /// answer: a download with no file name yet is still asking (Chromium reports it before the panel opens), and one
    /// cancelled there never gets a name. Pesto kept a "Cancelled" row for it, where Arc and Chrome's own list show nothing
    /// (bug-1645). A profile that doesn't ask has nothing to wait for.
    public static func hasPlace(asksWhereToSave: Bool, hasFileName: Bool) -> Bool { hasFileName || !asksWhereToSave }

    /// Whether the Downloads menu opens by itself as a download finishes (Settings ▸ Downloads), a closed sidebar coming out
    /// with it (bug-2296). Nothing moves when one starts. Only in a window on the Space in front: a panel over one on
    /// another Space brought that Space into view (bug-1459). Never over a page in full screen (a video), another list, the
    /// command bar or a dialog, nor in a window that another of Pesto's (a Little Window) is in front of.
    public static func showsFinished(setting: Bool, windowInView: Bool, pageFullscreen: Bool, panelOpen: Bool, dialogOpen: Bool,
                                     otherWindowInFront: Bool) -> Bool {
        setting && windowInView && !pageFullscreen && !panelOpen && !dialogOpen && !otherWindowInFront
    }

    /// The menu that opened by itself goes by itself, this long after the pointer was last over it. One the person clicked
    /// or typed in stays, as one they opened does.
    public static let listStays: TimeInterval = 4
    public static func listLeaves(taken: Bool, idle: TimeInterval, stays: TimeInterval = listStays) -> Bool { !taken && idle >= stays }

    /// How a closed sidebar comes in for a finished download, and the menu once it is out (bug-2297): it comes at once and
    /// settles without the swing of a sidebar the pointer called.
    public enum Arriving {
        public static let sidebarSlide: TimeInterval = 0.24
        public static let curve = (x1: 0.2, y1: 0.7, x2: 0.3, y2: 1.0)
        public static let menuFade: TimeInterval = 0.13
        /// The menu grows from this much of its size.
        public static let menuScale = 0.92
    }

    /// How the menu that opened by itself goes, and after it the sidebar that came out for the download (bug-2297): the menu
    /// fades back into its button, and the sidebar slides away right behind it, a quarter of a second in all. Arc's pace for a sidebar the pointer left,
    /// 0.1 s for both at once, felt forced where nobody had moved; two thirds of a second felt way too slow.
    public enum Leaving {
        public static let menuFade: TimeInterval = 0.12
        public static let sidebarWait: TimeInterval = 0.05
        public static let sidebarSlide: TimeInterval = 0.2
        /// The slide's curve: off gently, with a soft end.
        public static let curve = (x1: 0.3, y1: 0.0, x2: 0.4, y2: 1.0)
    }

    /// The Downloads menu lists this many, newest first; a search goes through all of them, and Show All opens the page.
    public static let listed = 5
}
