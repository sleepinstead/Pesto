import CoreGraphics

/// Where a dialog stands: over the middle of its page, halfway down its window. macOS 15 puts no sheet higher than that.
public enum DialogPlacement {
    /// The least room between a dialog and its window's edge.
    static let inset: CGFloat = 8

    /// The line AppKit hangs a sheet of size `dialog` from, in a window of size `window` (y up). `page` is where the pages are.
    public static func line(for dialog: CGSize, page: CGRect, window: CGSize) -> CGRect {
        // One taller than the window starts at its top.
        let above = max(inset, (window.height - dialog.height) / 2)
        let half = dialog.width / 2 + inset
        let middle = window.width > 2 * half ? min(max(page.midX, half), window.width - half) : window.width / 2
        return CGRect(x: (middle - dialog.width / 2).rounded(), y: (window.height - above).rounded(), width: dialog.width, height: 0)
    }
}
