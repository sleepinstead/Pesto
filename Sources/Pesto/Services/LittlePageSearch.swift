import AppKit
import PestoEngine

/// window's tabs, on the page of a Little Window or a Peek. It holds that window's find session too, so
/// a quote's Find on Page and the bar's own search are one session, as in a browser window.
@MainActor
final class LittlePageSearch {
    /// Stands for a tab in FindPageContext: one per window, so a conversation never moves to another's page.
    let id = UUID()
    private let browser: () -> PestoBrowser?
    /// The space the Peek covers, whose profile change ends the conversation as a tab's would.
    private let spaceID: () -> UUID?
    /// The page's document type was read: whether it can be asked about may have changed.
    private(set) var findState = PageSearch.FindState()
    private var findOwner: FindPageContext?
    /// A new document, or a new address on this one: what was read and found on the old one is stale.
    private var navigationRevision: UInt = 0

    init(browser: @escaping () -> PestoBrowser?, spaceID: @escaping () -> UUID?) {
        self.browser = browser
        self.spaceID = spaceID
    }

    // MARK: The page

    func findPageContext() -> FindPageContext? {
        guard let b = browser(), b.isCreated, !b.isClosed else { return nil }
        return FindPageContext(tabID: id, spaceID: spaceID() ?? id, runtime: ObjectIdentifier(b), navigationRevision: navigationRevision,
                                focusRevision: 0, url: b.currentURL, profilePath: b.profilePath, incognito: b.isIncognito)
    }

    /// A new document started loading, or the window has a new page: its search and reads are over.
    func pageChanged() {
        navigationRevision &+= 1
        findOwner = nil
        findState.clear()
    }

    /// The page's own address changed without a load (pushState): reads of the old address are stale, while
    /// the bar's search goes on as it did.
    func addressChanged() {
        navigationRevision &+= 1
    }
    @discardableResult
    func prepareFind(_ query: String, matchCase: Bool, purpose: PageSearch.FindPurpose) -> PageSearch.FindRequest? {
        guard let owner = findPageContext() else { stop(clearSelection: false); return nil }
        if findOwner != owner { findState.clear(); findOwner = owner }
        let request = findState.begin(query, matchCase: matchCase, purpose: purpose)
        return request
    }

    func find(_ query: String, forward: Bool, matchCase: Bool = false, purpose: PageSearch.FindPurpose = .ordinary) {
        guard let request = prepareFind(query, matchCase: matchCase, purpose: purpose), let b = browser() else { return }
        b.findText(query, forward: forward, matchCase: matchCase, findNext: true, generation: request.id, quote: purpose == .quote)
    }

    /// The search ends, and with it any quote being found.
    func stop(clearSelection: Bool) {
        findOwner = nil
        findState.clear()
        browser()?.stopFinding(clearSelection)
    }

    /// The page's answer: only the current search's counts count.
    func accept(count: Int, activeMatch: Int, generation: UUID, quote: Bool, identifier: Int, finalUpdate: Bool) -> Bool {
        findState.accept(generation, quote: quote, identifier: identifier, count: count, activeMatch: activeMatch, finalUpdate: finalUpdate)
    }

}
