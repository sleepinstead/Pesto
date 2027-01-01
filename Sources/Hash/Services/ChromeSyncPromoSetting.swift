import HashEngine
import HashCore
import Foundation

/// Hides Chrome's "Sync history" card on chrome://history in every profile (bug-1344; HashCore ChromeSyncPromos):
/// its button opens Google's Chrome-only sync sign-in, a 404 page in Hash. Run at launch, on each minute's pass, and as a
/// profile loads, so a profile's first chrome://history is already without it.
@MainActor
enum ChromeSyncPromoSetting {
    private static var listening = false

    static func apply(store: SidebarStore) {
        if !listening {
            listening = true
            ProfileLoads.add { path in write(profilePath: path) }
        }
        let paths = store.chromiumProfilePaths  // a tab container's folder too (bug-1535)
        for path in paths where HashEngineRuntime.loadState(ofProfile: path) == 2 { write(profilePath: path) }
    }

    private static func write(profilePath: String?) {
        let pref = ChromeSyncPromos.historyPageShownCountPref
        guard let json = ChromeSyncPromos.historyPageCountJSON(current: HashEngineRuntime.preference(pref, forProfile: profilePath))
        else { return }
        let ok = HashEngineRuntime.setPreference(pref, json: json, forProfile: profilePath)
        // No "<profile>: …" here: "Default:" holds "fault:", which every test's reject-log fault: refuses.
        HashLog.note("history sync card in \(profilePath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Default") hidden: \(ok ? "set" : "refused")")
    }
}
