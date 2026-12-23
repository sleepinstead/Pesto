import CoreGraphics

/// The sizes of Pesto's pop-up lists (search, downloads, extensions), measured from Dia's search menu (2x screenshot,
/// 22 Dec 2026): in points, from the panel's edge.
public enum ListPanelLayout {
    public static let width: CGFloat = 334
    public static let corner: CGFloat = 14
    public static let inset: CGFloat = 6
    /// The field's row; no line under it.
    public static let search: CGFloat = 49
    public static let fieldCenter: CGFloat = 23.5
    public static let row: CGFloat = 37
    public static let heading: CGFloat = 26
    /// From a heading's top to its words' middle.
    public static let headingCenter: CGFloat = 17.5
    public static let separator: CGFloat = 10
    /// The picked row's fill is this much smaller than the row on every side.
    public static let pickInset: CGFloat = 1

    public static let searchText: CGFloat = 17
    public static let headingText: CGFloat = 11
    public static let rowText: CGFloat = 13

    /// White on Dark, black on Light.
    public static let pickFill: CGFloat = 0.045
    public static let pressFill: CGFloat = 0.09
    public static let faintInk: CGFloat = 0.30
    public static let line: CGFloat = 0.14
    public static let edge: CGFloat = 0.165

    /// A panel's height for its rows: `lists` holds each heading's row count, `tail` the rows under the line.
    public static func height(lists: [Int], tail: Int) -> CGFloat {
        search + lists.reduce(0) { $0 + heading + CGFloat($1) * row } + (tail > 0 ? separator + CGFloat(tail) * row : 0) + inset
    }
}
