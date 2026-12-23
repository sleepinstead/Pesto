import AppKit
import PestoEngine

/// One Chromium page per profile made ahead, which the next tab that needs a page takes (SparePage
/// in PestoCore): the time Chromium spends making a page then falls between clicks, not on one.
/// Shared by every window's BrowserManager. A spare has no delegate and no tab; it stays
/// hidden and extensions don't see it (Pesto.setSpare) until a tab takes it.
@MainActor
final class SparePages {
    static let shared = SparePages()

    /// PESTO_SPARE_PAGES=0 turns spares off (for measuring).
    static let isEnabled = ProcessInfo.processInfo.environment["PESTO_SPARE_PAGES"] != "0"

    private var spares: [String: PestoBrowser] = [:]
    private var pending: [String: ScheduledWork] = [:]

    var allSpares: [PestoBrowser] { Array(spares.values) }

    /// A spare for `profilePath` that Chromium has finished making, or nil. It is no longer kept.
    func take(profilePath: String?) -> PestoBrowser? {
        let key = SparePage.key(profilePath: profilePath)
        guard Self.isEnabled, let b = spares[key] else { return nil }
        guard b.isCreated, !b.isClosed else { return nil }
        spares[key] = nil
        return b
    }

    /// Makes `profilePath`'s next spare `SparePage.refillDelay` from now, unless it has one.
    func refill(profilePath: String?, frame: NSRect, clock: Scheduler) {
        let key = SparePage.key(profilePath: profilePath)
        guard Self.isEnabled, PestoEngineRuntime.supportsSparePages(), spares[key] == nil, pending[key] == nil else { return }
        pending[key] = clock.after(SparePage.refillDelay) { [weak self] in
            guard let self else { return }
            self.pending[key] = nil
            if let old = self.spares[key], !old.isClosed { return }
            self.spares[key] = PestoBrowser(spareWithFrame: frame, profilePath: profilePath)
        }
    }

    /// Every spare and every pending refill goes (tests start from none).
    func dropAll() {
        for w in pending.values { w.cancel() }
        pending = [:]
        for b in spares.values { b.close() }
        spares = [:]
    }
}
