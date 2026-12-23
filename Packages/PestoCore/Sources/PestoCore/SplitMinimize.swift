import CoreGraphics
import Foundation

/// Minimizing a split's pane (Dia 1.62, "Reorder and minimize panes to keep what matters in view"): it leaves the row for a
/// small thumbnail in the split's bottom right corner and stays part of the split. A click on the thumbnail, or choosing
/// its tab any other way, brings it back to its place.
public enum SplitMinimize {
    /// The panes in the row: every one that isn't minimized. The chosen pane always shows, and a split never shows none.
    public static func shown(_ children: [UUID], minimized: [UUID], selected: UUID?) -> [UUID] {
        let out = children.filter { !minimized.contains($0) || $0 == selected }
        return out.isEmpty ? children : out
    }

    /// The thumbnails, in pane order.
    public static func thumbnails(_ children: [UUID], minimized: [UUID], selected: UUID?) -> [UUID] {
        let shown = Set(shown(children, minimized: minimized, selected: selected))
        return children.filter { !shown.contains($0) }
    }

    /// The split's minimized panes once `id` is minimized too, and the pane that takes the focus from it: the next one in
    /// the row, else the one before. Nil when `id` is the last pane showing, or no pane of the row.
    public static func minimizing(_ id: UUID, children: [UUID], minimized: [UUID], selected: UUID?) -> (minimized: [UUID], focus: UUID)? {
        let row = shown(children, minimized: minimized, selected: selected)
        guard row.count > 1, let i = row.firstIndex(of: id) else { return nil }
        let focus = selected != id && selected.map(row.contains) == true ? selected! : row[i + 1 < row.count ? i + 1 : i - 1]
        return (pruned(minimized.filter { $0 != focus } + [id], children: children) ?? [], focus)
    }

    /// Where a pane dropped at `index` of the panes on screen goes among all the split's children.
    public static func childIndex(_ index: Int, shown: [UUID], children: [UUID]) -> Int {
        guard index < shown.count, let i = children.firstIndex(of: shown[max(0, index)]) else { return children.count }
        return i
    }

    /// What is saved: only panes the split still has, each once; nil for none, so other splits' files don't change.
    public static func pruned(_ minimized: [UUID], children: [UUID]) -> [UUID]? {
        let out = children.filter(minimized.contains)
        return out.isEmpty ? nil : out
    }

    public static let thumbnail = CGSize(width: 144, height: 92)
    public static let thumbnailGap: CGFloat = 8
    /// From the panes' bottom right corner.
    public static let thumbnailInset: CGFloat = 12

    /// The thumbnails' frames in `area` (y up), the first at the left, as many as fit side by side.
    public static func frames(count: Int, in area: CGRect) -> [CGRect] {
        guard count > 0 else { return [] }
        let step = thumbnail.width + thumbnailGap
        let fit = max(1, Int((area.width - 2 * thumbnailInset + thumbnailGap) / step))
        return (0..<count).map { i in
            // The last row sits at the bottom, full from the right.
            let fromEnd = count - 1 - i
            return CGRect(x: area.maxX - thumbnailInset - thumbnail.width - CGFloat(fromEnd % fit) * step,
                          y: area.minY + thumbnailInset + CGFloat(fromEnd / fit) * (thumbnail.height + thumbnailGap),
                          width: thumbnail.width, height: thumbnail.height)
        }
    }
}
