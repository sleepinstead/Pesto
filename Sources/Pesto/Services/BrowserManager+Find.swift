import AppKit
import PestoEngine
import UniformTypeIdentifiers

/// Captured browser ownership, not a URL cache key. Reloading the same address changes the revision.
struct FindPageContext: Equatable {
    let tabID: UUID
    let spaceID: UUID
    let runtime: ObjectIdentifier
    let navigationRevision: UInt
    let focusRevision: UInt
    let url: String
    let profilePath: String?
    let incognito: Bool
    func at(navigationRevision: UInt) -> Self {
        Self(tabID: tabID, spaceID: spaceID, runtime: runtime, navigationRevision: navigationRevision,
             focusRevision: focusRevision, url: url, profilePath: profilePath, incognito: incognito)
    }
}

extension BrowserManager {
    func findPageContext() -> FindPageContext? {
        guard let rt = visibleRuntime, rt.browser.isCreated, !rt.browser.isClosed, !rt.discarded,
              rt.browser.isIncognito == store.isIncognito(item: rt.tabID),
              rt.browser.isIncognito || rt.browser.profilePath == store.profilePath(item: rt.tabID) else { return nil }
        return FindPageContext(tabID: rt.tabID, spaceID: store.focusedSpaceID(window: windowID), runtime: ObjectIdentifier(rt), navigationRevision: rt.navigationRevision,
                                focusRevision: findFocusRevision, url: rt.browser.currentURL,
                                profilePath: store.profilePath(item: rt.tabID), incognito: rt.browser.isIncognito)
    }
}
