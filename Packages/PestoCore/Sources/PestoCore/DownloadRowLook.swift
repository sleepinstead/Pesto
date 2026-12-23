import CoreGraphics

/// How a download in the list looks under the pointer (bug-896). It looked the same whatever the
/// pointer did, so it didn't look like something to pick, where the sidebar's tabs and Library ▸
/// Downloads' rows get the space's hover fill. Under the pointer a row gets that fill; pressed (to open
/// it, or dragged out) a file's row gets the selected tab's fill until the release or the drag's end.
/// A running, failed or cancelled download has nothing to open or drag, so it only hovers.
public enum DownloadsTrayRow {
    public enum Fill: Equatable, Sendable { case none, hover, pressed }

    /// The card reaches this far above and below the thumbnail, as the row's click area does, and
    /// stands this far in from the column's sides: 4 pt round the thumbnail, which is 8 pt in.
    public static let pad: CGFloat = 4
    /// Library ▸ Downloads' card corners.
    public static let corner: CGFloat = 10

    public static func height(thumbnail: CGFloat) -> CGFloat { thumbnail + 2 * pad }

    public static func fill(open: Bool, hovered: Bool, pressed: Bool, canOpen: Bool) -> Fill {
        guard open else { return .none }
        if pressed, canOpen { return .pressed }
        return hovered || pressed ? .hover : .none
    }

    /// What stands in a row's picture (bug-1747). Arc's running download shows the Library button's progress badge
    /// there (a pale disc under its blue ring, about 24 pt), a cancelled or failed one nothing, and a file its
    /// picture. Pesto showed the file type's icon on running, cancelled and failed rows alike.
    public enum Picture: Equatable, Sendable { case file, badge, none }

    public static func picture(finished: Bool, running: Bool) -> Picture {
        finished ? .file : running ? .badge : .none
    }

    /// Arc's ✕ on a running download's row, which cancels it (bug-1747): a 10 pt cross in the age line's grey,
    /// centred on the row, in a 24 pt box whose right edge is 5 pt inside the card's. The box takes the hover
    /// fill while the row is hovered. Cancelled and failed rows have none. Measured on the reporter's Arc
    /// recording (15 Dec 2026), 1x.
    public static func showsCancel(running: Bool) -> Bool { running }
    public static let cancelBox: CGFloat = 24
    public static let cancelGlyph: CGFloat = 10
    public static let cancelInset: CGFloat = 5
    public static let cancelCorner: CGFloat = 6
}
