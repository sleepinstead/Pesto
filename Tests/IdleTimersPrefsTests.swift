import AppKit
import PestoCore
import PestoEngine
import Foundation

// MARK: - Minimal app doubles so production DarkWebsitesSetting and LiveFolderManager compile directly.

@MainActor
final class SystemAppearance {
    static let shared = SystemAppearance()
    var macOSDark = false
}

@MainActor
final class SidebarStore {
    struct LiveRequestContext: Equatable {
        var plugin: LiveFolderPluginConfiguration?
    }

    let clock: Scheduler
    var settings = AppSettings()
    var chromiumProfilePaths: [String?] = [nil]
    var liveFolders: [SidebarItem] = []
    var liveFolderChanged: (UUID) -> Void = { _ in }
    var onChange: [@MainActor () -> Void] = []
    var expiredCalls = 0

    init(clock: Scheduler) {
        self.clock = clock
    }

    func notifyChanged() {
        for f in onChange { f() }
    }

    func addLiveFolder(_ item: SidebarItem) {
        liveFolders.append(item)
        notifyChanged()
    }

    func removeLiveFolder(_ id: UUID) {
        liveFolders.removeAll { $0.id == id }
        notifyChanged()
    }

    func expireLiveItems(olderThan: TimeInterval) { expiredCalls += 1 }
    func item(_ id: UUID) -> SidebarItem? { liveFolders.first { $0.id == id } }
    func liveFolder(containing id: UUID) -> SidebarItem? { nil }
    func profilePath(item id: UUID) -> String? { nil }
    func liveRequestContext(_ id: UUID) -> LiveRequestContext? { nil }
    func liveRepositories(_ id: UUID, fetched: [String]? = nil) -> [String] { [] }
    func updateLiveFolder(_ id: UUID, _ change: (inout LiveFolderData) -> Void) {}
    func applyPluginResults(_ snapshot: LiveFolderPluginSnapshot, to id: UUID, context: LiveRequestContext) {}
    func applyLiveFailure(_ error: LiveFolderError, to id: UUID, context: LiveRequestContext) {}
    func rename(_ id: UUID, to title: String) {}
    func tabs(under id: UUID) -> [SidebarItem] { [] }
    func space(_ id: UUID) -> Space? { nil }
    func isStandalone(space id: UUID) -> Bool { false }
    @discardableResult func createTab(url: String, in space: UUID? = nil, select: Bool, window: UUID) -> SidebarItem {
        SidebarItem.folder(url, parent: nil)
    }
    func focusedSpaceID(window: UUID) -> UUID { UUID() }
}

@MainActor
final class LiveFolderPluginStore {
    struct Entry {
        var package: LiveFolderPluginPackage
        var presentation: LiveFolderPluginPresentation
    }

    static let shared = LiveFolderPluginStore()
    var loaded = false
    var entries: [String: Entry] = [:]

    func reload() async { loaded = true }
    func isEnabled(_ id: String) -> Bool { false }
    func invoke(_ package: LiveFolderPluginPackage, method: String, input: Data,
                origins: [LiveFolderSessionOrigin], profile: String?,
                isCurrent: @escaping @MainActor () -> Bool = { true }) async throws -> Data {
        Data()
    }
}

@MainActor
final class AppCompositionStub {
    let clock: Scheduler
    init(clock: Scheduler) { self.clock = clock }
}

@MainActor
final class BrowserManagerStub {
    func beginRedirectRouting(for id: UUID, space: UUID) {}
}

@MainActor
final class MainWindowStub {
    let windowID = UUID()
    let browsers = BrowserManagerStub()
    func showWindow(_ sender: Any?) {}
}

@MainActor
final class AppDelegate {
    let store: SidebarStore
    let composition: AppCompositionStub
    let main = MainWindowStub()

    init(clock: Scheduler) {
        store = SidebarStore(clock: clock)
        composition = AppCompositionStub(clock: clock)
    }

    func relaunch() {}
    func confirmQuitCancellingDownloads() -> Bool { true }
    func prepareForUpdateRelaunch() {}
    func useNormalWindow(forSpace id: UUID? = nil) -> MainWindowStub { main }
    func autoUpdateBlocker() -> String? { nil }
}

@MainActor
final class DownloadHistory {
    static let shared = DownloadHistory()
    var hasRunningDownloads = false
}

@MainActor
final class AppDialog {
    struct Actions { var cancelIndex: Int? }
    static var presented: AppDialog?
    var title = ""
    var window: NSWindow?
    var isShowing = false
    var actions = Actions()
    func select(_ index: Int) {}
}

enum DialogClick {
    @MainActor static func post(_ title: String, in window: NSWindow) -> Bool { false }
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
    static func main() async {
        testDarkWebsitesSettingDeduplication()
        await testLiveFolderManagerTimerLifecycle()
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

    @MainActor
    private static func makeLiveFolder() -> SidebarItem {
        var folder = SidebarItem.folder("Pull Requests", parent: nil)
        folder.liveFolder = LiveFolderData()
        return folder
    }

    @MainActor
    private static func flushMainQueue() async {
        await withCheckedContinuation { done in
            DispatchQueue.main.async { done.resume() }
        }
    }

    @MainActor
    private static func testLiveFolderManagerTimerLifecycle() async {
        let clock = ManualScheduler()
        let store = SidebarStore(clock: clock)
        let manager = LiveFolderManager()
        var active = true
        manager.isAppActive = { active }

        // 1. Launch active with no live folders -> no 15 s timer.
        manager.start(store: store)
        expect(clock.pendingCount == 0, "no live folder timer when store has no live folders")

        // 2. Add first live folder while active -> timer starts.
        let first = makeLiveFolder()
        store.addLiveFolder(first)
        expect(clock.pendingCount == 1, "adding first live folder starts 15 s timer")

        // 3. Add second live folder -> still one timer.
        let second = makeLiveFolder()
        store.addLiveFolder(second)
        expect(clock.pendingCount == 1, "adding second live folder keeps one 15 s timer")

        // Timer fires while active.
        let beforeTicks = store.expiredCalls
        clock.advance(by: 15)
        expect(store.expiredCalls == beforeTicks + 1, "timer fires expireLiveItems while active")

        // 4. Resign active -> timer stops; advancing clock does nothing.
        active = false
        NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: nil)
        await flushMainQueue()
        expect(clock.pendingCount == 0, "didResignActive cancels live folder timer")
        let whileInactive = store.expiredCalls
        clock.advance(by: 60)
        expect(store.expiredCalls == whileInactive, "no live folder ticks while inactive")

        // 5. Become active -> timer resumes and immediately runs expiry pass.
        active = true
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        await flushMainQueue()
        expect(clock.pendingCount == 1, "didBecomeActive restarts live folder timer")
        expect(store.expiredCalls == whileInactive + 1, "didBecomeActive runs expireLiveItems on wake")

        // 6. Remove first live folder -> timer stays while second remains.
        store.removeLiveFolder(first.id)
        expect(clock.pendingCount == 1, "removing one of two live folders keeps timer")

        // 7. Remove last live folder -> timer stops.
        store.removeLiveFolder(second.id)
        expect(clock.pendingCount == 0, "removing last live folder stops timer")

        // 8. Add live folder while inactive -> stays stopped until didBecomeActive.
        active = false
        NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: nil)
        await flushMainQueue()
        let third = makeLiveFolder()
        store.addLiveFolder(third)
        expect(clock.pendingCount == 0, "adding live folder while inactive does not start timer")
        active = true
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        await flushMainQueue()
        expect(clock.pendingCount == 1, "didBecomeActive starts timer for folder added while inactive")
        manager.stop()
        expect(clock.pendingCount == 0, "stop cancels live folder timer")

        // 9. Persisted live folders at launch: active starts timer, inactive waits for activation.
        let persistedStore = SidebarStore(clock: clock)
        persistedStore.liveFolders = [makeLiveFolder()]
        let activeLaunch = LiveFolderManager()
        activeLaunch.isAppActive = { true }
        activeLaunch.start(store: persistedStore)
        expect(clock.pendingCount == 1, "launch with persisted live folder while active starts timer")
        activeLaunch.stop()
        expect(clock.pendingCount == 0, "stop cleans up active launch timer")

        let inactiveLaunch = LiveFolderManager()
        var wakeActive = false
        inactiveLaunch.isAppActive = { wakeActive }
        inactiveLaunch.start(store: persistedStore)
        expect(clock.pendingCount == 0, "launch with persisted live folder while inactive waits for activation")
        wakeActive = true
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        await flushMainQueue()
        expect(clock.pendingCount == 1, "persisted live folder timer starts when app becomes active")
        inactiveLaunch.stop()
    }
}
