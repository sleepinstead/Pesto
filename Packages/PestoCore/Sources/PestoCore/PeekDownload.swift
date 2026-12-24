import Foundation

/// A link that only downloads a file, opened in a Peek (bug-1756): the Peek comes up blank, the download starts, and
/// Arc then closes the Peek by itself. Pesto left the blank card for the user to close. A Peek whose page has loaded
/// nothing yet closes as its download starts, and the download carries on; one showing a page stays, a download
/// from it is the page's.
public enum PeekDownload {
    /// `pageCommitted`: the Peek's page has committed a load (it shows something). `closing`: it is on its way out.
    public static func closesPeek(isPeek: Bool, closing: Bool, pageCommitted: Bool) -> Bool {
        isPeek && !closing && !pageCommitted
    }

    /// The same for a tab: one opened by a link that only downloads never shows a page, and stayed behind as a blank tab.
    /// Chrome closes it. `navigationStarts`: how many pages it began to load; only its very first counts. `placed`: the
    /// download has its file's place, or is over, so the page isn't needed to follow it any more.
    public static func closesTab(pinned: Bool, pageCommitted: Bool, canGoBack: Bool, navigationStarts: Int, placed: Bool) -> Bool {
        !pinned && !pageCommitted && !canGoBack && navigationStarts == 1 && placed
    }
}
