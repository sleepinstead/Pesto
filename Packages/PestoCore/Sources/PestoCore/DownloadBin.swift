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

    /// Arc's download animation, the bin and the download's row in the downloads list, for a download that has just
    /// started. With "Ask Where to Save Each File" they wait for the save panel's answer: a download with no file name
    /// yet is still asking (Chromium reports it before the panel opens), and one cancelled there never gets a name.
    /// Pesto threw the file at the Library button while the panel was open and left it after Cancel (bug-1645), and kept a
    /// "Cancelled" row for it, where Arc and Chrome's own list show nothing. A profile that doesn't ask has nothing to
    /// wait for.
    public static func flies(asksWhereToSave: Bool, hasFileName: Bool) -> Bool { hasFileName || !asksWhereToSave }

    /// Whether the download glyph flies at a window's downloads button (DownloadFlight): only at a window on the Space in
    /// front with its downloads button shown. A Little Window's downloads land on the main window's button; with that
    /// window full screen on another Space (still visible to AppKit), the flight's panel, a child window of it, switched
    /// to that Space and back while Pesto was active: the first download from each new Little Window (bug-1459, the reporter's
    /// video on 0.1.71). The file still lands on the button; only the throw is left out.
    public static func flies(windowVisible: Bool, onActiveSpace: Bool, buttonShown: Bool) -> Bool {
        windowVisible && onActiveSpace && buttonShown
    }

    /// Whether the Downloads menu opens by itself as a download's glyph lands on the button: never over another list or a
    /// dialog, and not in a window that another of Pesto's (a Little Window) is in front of.
    public static func opensList(landed: Bool, panelOpen: Bool, dialogOpen: Bool, otherWindowInFront: Bool) -> Bool {
        landed && !panelOpen && !dialogOpen && !otherWindowInFront
    }

    /// The menu that opened by itself goes by itself, this long after the pointer was last over it. One the person clicked
    /// or typed in stays, as one they opened does.
    public static let listStays: TimeInterval = 4
    public static func listLeaves(taken: Bool, idle: TimeInterval, stays: TimeInterval = listStays) -> Bool { !taken && idle >= stays }

    /// The Downloads menu lists this many, newest first; a search goes through all of them, and Show All opens the page.
    public static let listed = 5
}
