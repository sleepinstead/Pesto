import AppKit
import PestoCore
import PestoEngine
import Foundation

// MARK: - Minimal app doubles so production DarkWebsitesSetting compiles directly.

@MainActor
final class SystemAppearance {
    static let shared = SystemAppearance()
    var macOSDark = false
}

@MainActor
final class SidebarStore {
    let clock: Scheduler
    var settings = AppSettings()
    var chromiumProfilePaths: [String?] = [nil]

    init(clock: Scheduler) {
        self.clock = clock
    }
}

// MARK: - Tests

@main
enum IdleTimersPrefsTests {
    private static var checks = 0

    private static func expect(_ condition: Bool, _ message: String) {
        checks += 1
        if !condition {
            FileHandle.standardError.write("FAIL: \(message)\n".data(using: .utf8)!)
            exit(1)
        }
    }

    @MainActor
    static func main() {
        testDarkWebsitesSettingDeduplication()
        print("Idle timers and prefs: \(checks) checks passed")
    }

    @MainActor
    private static func testDarkWebsitesSettingDeduplication() {
        let clock = ManualScheduler()
        let store = SidebarStore(clock: clock)
        let workProfile = "/profiles/Work"
        let refusedProfile = "/profiles/Refused"
        store.chromiumProfilePaths = [nil, workProfile]

        // 1. Legacy engine (engineSupportsAdaptiveDark == false), off -> reset once, then deduplicated.
        PestoEngineRuntime.supportsAdaptiveDark = false
        PestoEngineRuntime.loadedProfiles = ["Default"]
        PestoEngineRuntime.prefs = ["Default": [DarkWebsites.pref: "true"]]
        PestoEngineRuntime.resetRecorder()
        store.settings.darkenWebsites = false
        store.settings.websiteAppearance = .dark
        SystemAppearance.shared.macOSDark = true

        DarkWebsitesSetting.apply(store: store)
        expect(PestoEngineRuntime.resetPreferenceCalls.count == 1, "first off apply resets Default once")
        expect(PestoEngineRuntime.preferenceReads == 2, "first off apply reads before/after once")
        expect(PestoEngineRuntime.prefs["Default"]?[DarkWebsites.pref] == nil, "Default pref was cleared")

        DarkWebsitesSetting.apply(store: store)
        DarkWebsitesSetting.apply(store: store)
        expect(PestoEngineRuntime.resetPreferenceCalls.count == 1, "repeated off apply skips resetPreference")
        expect(PestoEngineRuntime.preferenceReads == 2, "repeated off apply skips preference reads")

        // 2. Toggle on -> off -> on -> off clears reset cache cleanly each time.
        store.settings.darkenWebsites = true
        DarkWebsitesSetting.apply(store: store)
        expect(PestoEngineRuntime.setPreferenceCalls.count == 1, "toggling on writes force-dark pref")
        expect(PestoEngineRuntime.prefs["Default"]?[DarkWebsites.pref] == "true", "Default pref is now true")

        DarkWebsitesSetting.apply(store: store)
        expect(PestoEngineRuntime.setPreferenceCalls.count == 1, "repeated on apply skips redundant setPreference")

        store.settings.darkenWebsites = false
        DarkWebsitesSetting.apply(store: store)
        expect(PestoEngineRuntime.resetPreferenceCalls.count == 2, "toggling back off resets Default again")

        DarkWebsitesSetting.apply(store: store)
        expect(PestoEngineRuntime.resetPreferenceCalls.count == 2, "second off apply after toggle is deduplicated")

        // 3. Refused reset is not cached and retries on next apply.
        store.chromiumProfilePaths = [nil, workProfile, refusedProfile]
        PestoEngineRuntime.loadedProfiles.insert(refusedProfile)
        PestoEngineRuntime.refuseResetProfiles = [refusedProfile]
        let resetsBeforeRefusal = PestoEngineRuntime.resetPreferenceCalls.count
        DarkWebsitesSetting.apply(store: store)
        expect(PestoEngineRuntime.resetPreferenceCalls.count == resetsBeforeRefusal + 1, "refused profile attempts reset")
        DarkWebsitesSetting.apply(store: store)
        expect(PestoEngineRuntime.resetPreferenceCalls.count == resetsBeforeRefusal + 2, "refused reset is retried on next apply")
        PestoEngineRuntime.refuseResetProfiles.removeAll()
        DarkWebsitesSetting.apply(store: store)
        expect(PestoEngineRuntime.resetPreferenceCalls.count == resetsBeforeRefusal + 3, "once accepted, refused profile resets")
        DarkWebsitesSetting.apply(store: store)
        expect(PestoEngineRuntime.resetPreferenceCalls.count == resetsBeforeRefusal + 3, "accepted reset is now cached")

        // 4. ProfileLoads: newly loaded profile resets once; profile reload clears cache and re-resets.
        let resetsBeforeWork = PestoEngineRuntime.resetPreferenceCalls.count
        PestoEngineRuntime.prefs[workProfile] = [DarkWebsites.pref: "true"]
        PestoEngineRuntime.fireProfileLoaded(workProfile)
        expect(PestoEngineRuntime.resetPreferenceCalls.count == resetsBeforeWork + 1, "ProfileLoads resets newly loaded profile")
        expect(PestoEngineRuntime.prefs[workProfile]?[DarkWebsites.pref] == nil, "Work pref was cleared on load")

        DarkWebsitesSetting.apply(store: store)
        expect(PestoEngineRuntime.resetPreferenceCalls.count == resetsBeforeWork + 1, "apply skips Work after ProfileLoads reset")

        // Simulate profile reload with stale pref on disk.
        PestoEngineRuntime.prefs[workProfile] = [DarkWebsites.pref: "true"]
        PestoEngineRuntime.fireProfileLoaded(workProfile)
        expect(PestoEngineRuntime.resetPreferenceCalls.count == resetsBeforeWork + 2, "reloaded profile re-resets pref")
        expect(PestoEngineRuntime.prefs[workProfile]?[DarkWebsites.pref] == nil, "reloaded Work pref was cleared")

        // 5. Adaptive dark engine (engineSupportsAdaptiveDark == true):
        // legacyPref is always false; toggling darkenWebsites updates engine plan without redundant pref reads/resets.
        PestoEngineRuntime.supportsAdaptiveDark = true
        let adaptiveProfile = "/profiles/Adaptive"
        store.chromiumProfilePaths = [nil, workProfile, adaptiveProfile]
        PestoEngineRuntime.loadedProfiles.insert(adaptiveProfile)
        PestoEngineRuntime.prefs[adaptiveProfile] = [DarkWebsites.pref: "true"]
        PestoEngineRuntime.resetRecorder()

        store.settings.darkenWebsites = true
        DarkWebsitesSetting.apply(store: store)
        expect(PestoEngineRuntime.resetPreferenceCalls.map(\.profile) == [adaptiveProfile],
               "adaptive engine resets only newly loaded profile, skipping already-reset Default and Work")
        expect(PestoEngineRuntime.adaptiveDarkCalls.count == 1 && PestoEngineRuntime.adaptiveDarkCalls.last?.everywhere == true,
               "adaptive engine receives plan with everywhere=true")

        let readsAfterFirstAdaptive = PestoEngineRuntime.preferenceReads
        store.settings.darkenWebsites = false
        DarkWebsitesSetting.apply(store: store)
        store.settings.darkenWebsites = true
        DarkWebsitesSetting.apply(store: store)
        expect(PestoEngineRuntime.resetPreferenceCalls.count == 1, "toggling dark websites on adaptive engine causes zero extra resets")
        expect(PestoEngineRuntime.preferenceReads == readsAfterFirstAdaptive, "toggling dark websites on adaptive engine causes zero extra pref reads")
        expect(PestoEngineRuntime.adaptiveDarkCalls.count == 3, "engine plan updated on each toggle")

        PestoEngineRuntime.fireProfileLoaded(adaptiveProfile)
        expect(PestoEngineRuntime.resetPreferenceCalls.count == 2, "profile reload on adaptive engine still re-resets legacy pref")
    }
}
