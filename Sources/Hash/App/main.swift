import AppKit
import HashEngine

/// During a custom full-screen entry, deliver typing to the new bar's field editor before AppKit
/// can discard it on the way to the key window (bug-1318).
@objc(HashBrowserApplication)
final class HashBrowserApplication: HashApplication {
    override func sendEvent(_ event: NSEvent) {
        // The bar drawn in its browser window (bug-1927) has the keys there: the event is the browser window's.
        if event.type == .keyDown, isActive,
           let panel = event.overlayOrWindow as? CommandBarPanel, panel.isKeyWindow,
           let host = panel.parent?.windowController as? MainWindowController,
           host.acceptsEarlyTyping, host.openCommandPanel === panel,
           event.modifierFlags.isDisjoint(with: [.command, .control, .function]), event.characters?.isEmpty == false,
           let editor = panel.firstResponder as? NSTextView, editor.isFieldEditor {
            if let window = panel.hostWindow { window.sendEvent(event) } else { panel.sendEvent(event) }
            return
        }
        super.sendEvent(event)
    }
}

// A web app's launcher that started this Hash names the data folder its app belongs to (bug-2072): a copy of Hash on a folder
// of its own comes back on that folder, not on the default one, before anything reads the data folder.
if let folder = WebAppLaunch.dataFolder(arguments: CommandLine.arguments, environment: ProcessInfo.processInfo.environment,
                                        defaultFolder: AppPaths.defaultSupportDir.path) {
    setenv("HASH_DATA_DIR", folder, 1)
}
if CommandLine.arguments.dropFirst().first == ChromiumFilterLists.origin { ChromiumFilterLists.watch() }
// Chromium's DevTools pipe (extension buttons' popups) can only use descriptors 3 and 4: hold them before AppKit
// or anything else opens a file, and let go just before Chromium starts (bug-752).
HashStartup.configure(protectedMedia: ProtectedMediaModule.installed != nil)
let pipeDescriptorsAtLaunch = DevToolsPipeDescriptors.reserve()

// `Hash 'ext+container:…'` from a shell (bug-1716): handed to Hash through macOS, as `open` would, before anything of Hash starts.
ContainerLinkOpen.handOverFromCommandLine(Array(CommandLine.arguments.dropFirst()))

MainActor.assumeIsolated {
    // Start-up phases count from here, before AppDelegate decodes the data folder's files.
    AutoFillHeuristics.install()
    HashMenuHooks.install()
    Perf.launch()
    // Order matters: the bridge's NSApplication (HashApplication) must exist before Chromium
    // initializes, and Chromium must be initialized before any browser is made.
    let app = HashBrowserApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    // And stays Hash's: Chrome's AppController, made on first use, would take it (bug-2069).
    ChromeAppController.keepOut()
    Perf.phase("storeLoaded")

    // The newest copy of Hash runs: an older Hash holding the profile quits rather than receiving this launch (NewestCopy).
    NewestCopy.replaceOlderRunningCopy()

    // Passwords and cookies staged by the import go into the profile while no
    // Chromium has it open: before initializing, and only when no other Hash runs.
    // The run loop has not started, so the list can still hold a Hash that just quit.
    let me = ProcessInfo.processInfo.processIdentifier
    // No other Hash runs at all: Hash's Keychain item and the performance recorder are the Mac's, not a folder's.
    let noOtherHash = !NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").contains(where: { $0.processIdentifier != me && kill($0.processIdentifier, 0) == 0 })
    // No other Hash has this data folder open (Chromium's profile lock in it): another Hash with a folder of its own,
    // such as a test copy while the installed Hash runs, leaves it to this one (DataFolderOwner, bug-299).
    let lockTarget = try? FileManager.default.destinationOfSymbolicLink(atPath: AppPaths.chromiumCache.appendingPathComponent("SingletonLock").path)
    var hostBytes = [CChar](repeating: 0, count: 256)
    let host = gethostname(&hostBytes, hostBytes.count) == 0 ? String(cString: hostBytes) : ""
    let profileIsFree = DataFolderOwner.isFree(lockTarget: lockTarget, host: host, me: me) { kill($0, 0) == 0 }
    HashLog.startSession(owner: profileIsFree)
    // Cookies and passwords move from the mock keychain to Hash's Keychain item first,
    // staged imports included, so everything below writes with the key Chromium reads.
    SafeStorage.prepare(profileIsFree: profileIsFree && noOtherHash)
    if profileIsFree {
        let profile = AppPaths.chromiumCache.appendingPathComponent("Default", isDirectory: true)
        if CredentialImport.hasPending { CredentialImport.applyPending(root: AppPaths.chromiumCache) }
        CredentialImport.repairImportedCookies(profileDir: profile)
        ProfileCleanup.run()
    }

    NativeMessagingHosts.link(into: AppPaths.chromiumCache)

    let extensions = ExtensionStore.loadList(profileIsFree: profileIsFree)
    var paths = extensions.paths
    var scopes = extensions.profiles
    if profileIsFree {
        do {
            paths.append(try ChromiumFilterLists.install())
            scopes = scopes.map { $0 + ",*" }
        } catch { HashLog.note("network filter setup failed: " + error.localizedDescription) }
    }
    HashEngineRuntime.setExtensionPaths(paths, profiles: scopes)
    if let p = extensions.profiles { HashLog.note("extension profiles: \(p)") }

    // Chromium's language follows macOS as in Chrome and Arc: it picks the voice for speech
    // without a lang (bug-167), Chromium's own pages and dialogs, and pages' default date format.
    let framework = EngineFramework.bundleURL
    let locale = ChromiumLocale.pick(available: framework.flatMap { Bundle(url: $0) }?.localizations ?? [],
                                     preferredLanguages: Locale.preferredLanguages)
    HashLog.note("chromium locale: \(locale ?? "en-US (default)") for \(Locale.preferredLanguages.prefix(3).joined(separator: ","))")
    // macOS's own parts of Hash (open and save panels, the menu items it adds) take the bundle's language: one of
    // Chromium's, which Info.plist declares as Arc's bundle does (bug-2077, bundle-language test).
    HashLog.note("bundle language: \(Bundle.main.preferredLocalizations.first ?? "-")")
    let useChromeStyle = ProcessInfo.processInfo.environment["HASH_CHROME_STYLE"] == "1"
    // Freed last, right before the pipe is made (as runMessageLoop starts).
    let freed = DevToolsPipeDescriptors.release()
    HashLog.note(DevToolsPipeDescriptors.logLine(found: pipeDescriptorsAtLaunch, freed: freed))
    // Hash.app replaced while this Hash started: the new copy opens instead of Chrome stopping on its files.
    ReplacedAtLaunch.check()
    let started = HashEngineRuntime.initialize(withCachePath: AppPaths.chromiumCache.path,
                                           userAgentProduct: "",
                                           logPath: AppPaths.log.path,
                                           locale: locale,
                                           useChromeStyle: useChromeStyle,
                                           useMockKeychain: !SafeStorage.usesKeychain)
    // Chromium didn't start: another Hash is running and got our command line (just activate it), or it failed.
    @MainActor func didNotStart() -> Never {
        if HashEngineRuntime.anotherInstanceWasNotified() {
            NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "local.armaan.hash-browser")
                .first { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }?
                .activate()
            exit(0)
        }
        let alert = AppDialog(title: "Hash could not start Chromium",
                              message: "See \(AppPaths.log.path).", picture: .problem)
        alert.runModal()
        exit(1)
    }
    if !started { didNotStart() }

    // Once Chromium is up, inside runMessageLoop.
    var ready = false
    HashEngineRuntime.whenReady {
        ready = true
        ChromiumFilterLists.finishStartupProfileInstall()
        ChromiumBluetoothCache.install()
        ChromiumHistorySwipe.install()
        ChromiumQuitCancel.install { delegate.quitWasCancelled() }

        // Only now: the "another Hash is running" and failed-start exits above leave no session marker.
        Perf.phase("chromiumStarted")
        let info = Bundle.main.infoDictionary
        // Spelled out with their types: as one interpolated expression this line took the compiler about a second, on
        // every build (main.swift's top-level code is type-checked whenever the module is).
        let shortVersion: String = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let bundleVersion: String = info?["CFBundleVersion"] as? String ?? "?"
        let recording: Bool = PerfSessionRules.recording(setting: delegate.store.settings.perfRecording,
                                                         environment: ProcessInfo.processInfo.environment)
        PerfRecorder.configure(owner: profileIsFree && noOtherHash,
                               recording: recording,
                               config: .init(folder: AppPaths.file("Perf"), chromiumFolder: AppPaths.chromiumCache),
                               hashVersion: "\(shortVersion) (\(bundleVersion))",
                               chromiumVersion: HashEngineRuntime.chromiumVersion(), onboarding: delegate.needsOnboarding)

        // Belt and braces: Chromium's run loop drives NSApplication and should call
        // applicationDidFinishLaunching, but bootstrapping is idempotent either way.
        DispatchQueue.main.async { delegate.bootstrapIfNeeded() }
        HitchMonitor.startIfRequested()
    }
    // Chromium features for this macOS (ChromiumStartFeatures): no occlusion checker on 27 (bug-848), macOS's share
    // picker from 15 (bug-1194), installed sites' notifications under their own icons (bug-2071).
    let productVersion: String = {
        var size = 0
        guard sysctlbyname("kern.osproductversion", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.osproductversion", &bytes, &size, nil, 0) == 0 else { return "" }
        return String(cString: bytes)
    }()
    let macOS = ChromiumStartFeatures.macOSMajor(environment: ProcessInfo.processInfo.environment,
                                                 actual: ChromiumStartFeatures.major(productVersion: productVersion)
                                                     ?? ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
    // Page banners on UNUserNotificationCenter only where macOS can name the app: elsewhere it raises and Hash ends.
    let notificationsUsable = ChromiumStartFeatures.notificationCenterUsable(bundleIdentifier: Bundle.main.bundleIdentifier,
                                                                             bundlePath: Bundle.main.bundlePath)
    if !notificationsUsable { HashLog.note("Notifications: macOS can't read Hash's bundle identifier; page banners are off") }
    HashEngineRuntime.setEnabledFeatures(ChromiumStartFeatures.launch(macOSMajor: macOS, notificationCenterUsable: notificationsUsable))
    HashEngineRuntime.runMessageLoop()
    if !ready { didNotStart() }
    PerfRecorder.quit()
    // A log that ends without this line ended in a crash or a forced quit.
    HashLog.note("Hash quits")
    HashLog.flush()
    delegate.applicationWillShutdown()
    HashEngineRuntime.shutdown()
}
