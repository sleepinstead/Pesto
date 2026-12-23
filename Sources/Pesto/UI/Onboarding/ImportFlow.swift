import AppKit
import Observation
import UniformTypeIdentifiers

// The import window and the first launch, which are one window: what it reads, brings over and changes. What it says and
// which page follows which is PestoCore's (ImportFlow.swift); ImportRootView draws it.

/// What the app does once the window is done.
struct ImportOutcome {
    /// The first space that came over.
    var focusSpaceID: UUID?
    /// Extensions and passwords come in as Chromium starts.
    var restart = false
}

/// A site offered on "Pin your favorites".
struct PinCandidate: Identifiable, Hashable {
    var id: String { host }
    let host: String
    let name: String
    let url: String
}

@MainActor
@Observable
final class ImportFlowModel {
    /// A row's list, opened with Choose.
    enum List { case spaces, profiles, extensions }

    let mode: ImportMode
    /// Browsers with something to bring over, and the two that need a file.
    let sources: [ImportSource]
    private(set) var page: ImportPage
    private(set) var list: List?

    // The picked browser.
    private(set) var source: ImportSource?
    private(set) var plan: ImportPlan?
    private(set) var loadError: String?
    /// macOS won't let Pesto read the picked browser's folder until Pesto has Full Disk Access.
    private(set) var needsFullDiskAccess = false
    /// Dia 1.55 encrypts its sidebar with the Keychain secret of its passwords: what is in it is known once that is read.
    private(set) var sidebarLocked = false
    private(set) var profiles: [ChromiumProfile] = []
    private(set) var extensions: [ImportableExtension] = []

    // What is chosen of it.
    private(set) var pickedSpaces: Set<Int> = []
    private(set) var pickedProfiles: Set<String> = []
    private(set) var pickedExtensions: Set<String> = []
    private(set) var off: Set<ImportPart> = []

    // Safari's export, a bookmarks file, or Firefox's and Zen's passwords.
    private(set) var fileName: String?
    private(set) var fileError: String?
    private(set) var readingFile = false
    private var fileLogins: [ImportedLogin] = []
    private var fileTopSites: [TopSite] = []

    /// The import under way or over.
    private(set) var run: ImportRun?

    // Set up.
    let offersDefaultBrowser: Bool
    var makeDefault = true
    var launchAtLogin: Bool
    private(set) var applyingSetup = false
    private(set) var setupError: String?

    // Pins.
    private(set) var pinCandidates: [PinCandidate] = []
    private(set) var pinIcons: [String: NSImage] = [:]
    private(set) var pickedPins: Set<String> = []

    // Look.
    private(set) var color: SpaceColor?

    @ObservationIgnored private let planLoader = ImportPlanLoader()
    @ObservationIgnored private let store: SidebarStore
    @ObservationIgnored private let favicons: FaviconCache
    @ObservationIgnored private let system = SystemIntegration.shared
    @ObservationIgnored private let onClose: () -> Void
    @ObservationIgnored private let onFinish: (ImportOutcome) -> Void

    /// Counts imports and their cancels, so what an earlier one still waits for is dropped.
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var firstSpace: UUID?
    /// The sidebar's part came over: what of it, and the Pesto profiles the browser's profiles are on (bug-131).
    @ObservationIgnored private var applied: SidebarStore.ImportResult?
    @ObservationIgnored private var importedExtensions = 0
    @ObservationIgnored private var staged = false
    @ObservationIgnored private var pinsLoaded = false

    init(store: SidebarStore, favicons: FaviconCache, mode: ImportMode, onClose: @escaping () -> Void, onFinish: @escaping (ImportOutcome) -> Void) {
        self.store = store
        self.favicons = favicons
        self.mode = mode
        self.onClose = onClose
        self.onFinish = onFinish
        let byID = Dictionary(uniqueKeysWithValues: ImportSource.allCases.filter(\.isAvailable).map { ($0.id, $0) })
        sources = ImportSourceList.ordered(Array(byID.keys)).compactMap { byID[$0] }
        page = .first(mode)
        system.refresh()
        offersDefaultBrowser = !system.isDefaultBrowser
        launchAtLogin = system.launchesAtLogin
        if page == .pick { selectFirst() }
    }
}

extension ImportFlowModel {
    // MARK: From page to page

    func next() {
        guard let to = page.next(mode, offersPins: offersPins) else { return finish(restart: needsRestart) }
        if page == .running, let firstSpace { store.focusSpace(firstSpace) }
        show(to)
    }

    private func show(_ to: ImportPage) {
        page = to
        list = nil
        switch to {
        case .pick: if source == nil { selectFirst() }
        case .pins: loadPins()
        case .look: color = store.focusedSpace.theme == .firstSpace ? .graphite : SpaceColor(theme: store.focusedSpace.theme)
        default: break
        }
    }

    private func finish(restart: Bool) { onFinish(ImportOutcome(focusSpaceID: firstSpace, restart: restart)) }

    var isRunning: Bool { page == .running && run?.isRunning == true }
    var closesNow: Bool { page.closes(mode, running: isRunning) }

    /// The page's left button, and Esc.
    func leave() {
        switch page {
        case .pick where list != nil: list = nil
        case .pick where mode.isWelcome, .pins: next()
        case .running: if let action = run?.leave?.action { perform(action) } else { close() }
        default: close()
        }
    }

    private func close() { if closesNow { onClose() } }

    /// The page's main button, and Return.
    func proceed() {
        switch page {
        case .welcome: next()
        case .setup: applySetup()
        case .pick:
            if list != nil { list = nil } else if needsFullDiskAccess { openFullDiskAccessSettings() } else { start() }
        case .running: if let action = run?.main?.action { perform(action) }
        case .pins: if !pickedPins.isEmpty { pin() }
        case .look: next()
        }
    }

    func perform(_ action: ImportRun.Action) {
        switch action {
        case .cancel: cancel()
        case .later: finish(restart: false)
        case .restart: finish(restart: true)
        case .done: mode.isWelcome ? next() : finish(restart: false)
        case .retry:
            run?.retry()
            bring()
        case .skip:
            run?.skipFailed()
            if run?.main?.action == .done { perform(.done) }
        }
    }

    // MARK: Set up

    var blocksAds: Bool {
        get { store.settings.adAwayEnabled }
        set { store.settings.adAwayEnabled = newValue }
    }
    var blocksTrackers: Bool {
        get { store.settings.anudeepEnabled }
        set { store.settings.anudeepEnabled = newValue }
    }

    /// macOS asks about the default browser itself. A login item it refuses is worth reading before the page goes: Continue
    /// moves on then instead of asking again. Pesto never changes the Dock (bug-1962).
    private func applySetup() {
        guard !applyingSetup else { return }
        guard setupError == nil else { return next() }
        applyingSetup = true
        Task { @MainActor in
            if makeDefault, offersDefaultBrowser, !system.isDefaultBrowser { await system.makeDefaultBrowser() }
            if launchAtLogin != system.launchesAtLogin { setupError = system.setLaunchAtLogin(launchAtLogin) }
            applyingSetup = false
            if setupError == nil, page == .setup { next() }
        }
    }

    // MARK: The browser

    /// One that is read from its own folder where there is one: Safari and a bookmarks file need steps first.
    private func selectFirst() { if let first = sources.first(where: { !$0.needsExportedFile }) ?? sources.first { load(first) } }

    func select(_ s: ImportSource) {
        list = nil
        if s != source { load(s) }
    }

    private func load(_ s: ImportSource) {
        source = s
        plan = nil
        loadError = nil
        off = []
        clearFile()
        fileTopSites = []
        profiles = []
        extensions = []
        planLoader.cancel()
        needsFullDiskAccess = s.needsFullDiskAccess
        sidebarLocked = !needsFullDiskAccess && s.kind == .dia && DiaImporter.hasEncryptedSidebar
        guard !needsFullDiskAccess, !s.needsExportedFile else { return }
        profiles = s.credentialProfiles
        extensions = s.extensions().filter { !ExtensionStore.isInstalled(id: $0.id) }
        pickedProfiles = Set(profiles.map(\.id))
        pickedExtensions = Set(extensions.filter(\.isEnabled).map(\.id))
        guard !sidebarLocked else { return setPlan(ImportPlan(source: s.name)) }
        planLoader.load({ try s.plan() }) { result in
            switch result {
            case .success(let plan): self.setPlan(plan)
            case .failure(let error): self.loadError = error.localizedDescription
            }
        }
    }

    private func setPlan(_ p: ImportPlan) {
        plan = p
        pickedSpaces = Set(p.spaces.indices)
    }

    var isLoading: Bool { source?.needsExportedFile == false && !needsFullDiskAccess && plan == nil && loadError == nil }

    /// Back from System Settings: the browser is read again once Full Disk Access is on.
    func recheckFullDiskAccess() {
        guard page == .pick, needsFullDiskAccess, let source, !source.needsFullDiskAccess else { return }
        load(source)
    }

    func openFullDiskAccessSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
    }

    // MARK: What of it

    var offer: ImportOffer? {
        guard let source, let plan, !source.needsExportedFile else { return nil }
        var o = ImportOffer(browser: source.name)
        o.off = off
        if sidebarLocked {
            o.lockedSidebar = !off.contains(.spaces)
        } else {
            let report = plan.selecting(spaces: pickedSpaces, favorites: true).report(includeArchive: true)
            o.spaces = .init(picked: pickedSpaces.count, all: plan.spaces.count)
            o.favorites = report[.favorites].copied
            o.archive = plan.archive.count
            o.hasSettings = !plan.settings.isEmpty
        }
        if [.firefox, .zen].contains(source.kind) {
            o.passwords = .file(count: fileName == nil ? nil : fileLogins.count, name: fileName ?? "")
        } else if !profiles.isEmpty {
            o.passwords = .keychain(.init(picked: pickedProfiles.count, all: profiles.count))
        }
        o.extensions = .init(picked: pickedExtensions.count, all: extensions.count)
        return o
    }

    /// What an import brings now.
    var parts: [ImportPart] {
        guard source?.needsExportedFile == true else { return offer?.chosen ?? [] }
        return (fileBookmarks > 0 ? [.bookmarks] : []) + (fileLogins.isEmpty ? [] : [.passwords])
    }
    private var fileBookmarks: Int { plan?.spaces.reduce(0) { $0 + $1.itemCount } ?? 0 }
    var fileWords: String { ImportOffer.fileWords(bookmarks: fileBookmarks, passwords: fileLogins.count) }

    func open(_ part: ImportPart) { list = part == .spaces ? .spaces : part == .extensions ? .extensions : .profiles }

    func turn(_ part: ImportPart, on: Bool) {
        if part == .passwords { pickedProfiles = on ? Set(profiles.map(\.id)) : [] } else if on { off.remove(part) } else { off.insert(part) }
    }

    func toggle(space i: Int) { pickedSpaces.formSymmetricDifference([i]) }
    func toggle(profile id: String) { pickedProfiles.formSymmetricDifference([id]) }
    func toggle(extension id: String) { pickedExtensions.formSymmetricDifference([id]) }

    var allOfListPicked: Bool {
        switch list {
        case .spaces: return pickedSpaces.count == plan?.spaces.count
        case .profiles: return pickedProfiles.count == profiles.count
        case .extensions: return pickedExtensions.count == extensions.count
        case nil: return false
        }
    }
    func pickList(all: Bool) {
        switch list {
        case .spaces: pickedSpaces = all ? Set((plan?.spaces ?? []).indices) : []
        case .profiles: pickedProfiles = all ? Set(profiles.map(\.id)) : []
        case .extensions: pickedExtensions = all ? Set(extensions.map(\.id)) : []
        case nil: break
        }
    }

    /// The profiles an extension will load in, by name, while the picked spaces bring Arc profiles along; nil when it loads
    /// in every profile (bug-131).
    func profileNames(of e: ImportableExtension) -> [String]? {
        guard let plan else { return nil }
        var map = ImportProfileMap()
        var names = ["Default": store.profileName(nil)]
        for sp in plan.selecting(spaces: pickedSpaces, favorites: false).spaces {
            if let p = sp.profile { map.folders[p.folder] = p.folder; names[p.folder] = p.name } else { map.folders["Default"] = "Default" }
        }
        // Pesto profiles the import doesn't reuse keep counting as profiles the extension may miss.
        let others = store.profiles.filter { p in !names.values.contains(p.name) }.map(\.directoryName)
        guard let targets = map.extensionProfiles(sources: e.sourceProfiles, allFolders: Set(["Default"] + map.folders.values + others)) else { return nil }
        return targets.sorted { $0 == "Default" || ($1 != "Default" && (names[$0] ?? $0) < (names[$1] ?? $1)) }.map { names[$0] ?? $0 }
    }

    // MARK: A file

    var fileTypes: [UTType] {
        switch source?.kind {
        case .safari: return [.zip, .folder]
        case .bookmarksFile: return [.html]
        default: return [.commaSeparatedText]
        }
    }

    /// Safari's exported .zip or folder (bookmarks, history, passwords), a bookmarks .html (bug-928), or Firefox's or Zen's
    /// exported passwords.
    func readFile(_ url: URL) {
        guard let source, !readingFile else { return }
        readingFile = true
        fileError = nil
        let kind = source.kind
        Task { @MainActor in
            let result = await Task.detached(priority: .userInitiated) { () -> Result<SafariExport, Error> in
                Result {
                    if kind == .safari { return try SafariImporter.read(url) }
                    if kind == .bookmarksFile { return try BookmarksFileImporter.read(url) }
                    guard url.pathExtension.lowercased() == "csv", let text = try? String(contentsOf: url, encoding: .utf8) else { throw SafariExportError.invalid }
                    let logins = PasswordCSV.logins(in: text)
                    if logins.isEmpty { throw SafariExportError.invalid }
                    return SafariExport(plan: ImportPlan(source: source.name), logins: logins, topSites: [])
                }
            }.value
            readingFile = false
            // Another browser was picked meanwhile.
            guard source == self.source else { return }
            switch result {
            case .success(let export):
                fileName = url.lastPathComponent
                if kind.takesExportedFile { setPlan(export.plan) }
                fileTopSites = export.topSites
                fileLogins = export.logins
            case .failure(let error):
                clearFile()
                fileError = error.localizedDescription
            }
        }
    }

    func clearFile() {
        fileName = nil
        fileError = nil
        fileLogins = []
        if source?.kind.takesExportedFile == true { plan = nil }
    }

    // MARK: Importing

    private var needsRestart: Bool { importedExtensions > 0 || staged }
    private static let sidebar: [ImportPart] = [.spaces, .bookmarks, .favorites, .archive, .settings]

    func start() {
        guard page == .pick, let source, !parts.isEmpty else { return }
        run = ImportRun(browser: source.name, mode: mode, parts: parts)
        applied = nil
        page = .running
        // From now on Pesto may read this browser's folder for what follows from the import: its native messaging manifests
        // (1Password, Bitwarden…) link at once, and at every launch (bug-757).
        NativeMessagingHosts.recordImport(from: source, into: AppPaths.chromiumCache)
        bring()
    }

    private func bring() {
        turn += 1
        let mine = turn
        Task { @MainActor in
            await bringWaiting(mine)
            guard mine == turn else { return }
            seedPinnedExtensions()
            run?.needsRestart = needsRestart
            run?.finish()
        }
    }

    /// Nothing is in yet: back to the list, as if it had not begun. Else what is in stays.
    private func cancel() {
        turn += 1
        if applied != nil { for part in Self.sidebar { sidebarDone(part) } }
        if importedExtensions > 0, run?[.extensions] != nil { set(.extensions, .done, count: importedExtensions) }
        run?.needsRestart = needsRestart
        if run?.stop() != true {
            run = nil
            page = .pick
        }
    }

    private func set(_ part: ImportPart, _ state: ImportStep.State, count: Int? = nil) {
        run?[part]?.state = state
        if let count { run?[part]?.count = count }
    }
    private func waits(_ part: ImportPart) -> Bool { run?[part]?.state == .waiting }

    /// Every step that waits, in its order. `mine` is no longer the turn once it was cancelled.
    private func bringWaiting(_ mine: Int) async {
        var credentials: ImportedCredentials? = source?.keychainService == nil ? ImportedCredentials(logins: fileLogins) : nil
        if sidebarLocked, waits(.spaces) {
            set(.spaces, .unlocking)
            let read = await unlock(profiles: waits(.passwords), sidebar: true)
            guard mine == turn else { return }
            switch read.sidebar {
            case .success(let plan)?:
                sidebarLocked = false
                setPlan(plan)
                run?.add((offer?.chosen ?? []).filter(Self.sidebar.contains))
                set(.spaces, .waiting)
            // Dia's older files no longer match its sidebar: they are not brought instead.
            case .failure(let error)?: set(.spaces, .failed(Self.words(for: error)))
            case nil: break
            }
            if waits(.passwords) {
                switch read.credentials {
                case .success(let c): credentials = c
                case .failure(let error): set(.passwords, .failed(Self.words(for: error)))
                }
            }
        }

        // The sidebar is filled at once; its rows land one after the other, so each is seen.
        let sidebar = Self.sidebar.filter(waits)
        if !sidebar.isEmpty { apply(sidebar) }
        for part in sidebar {
            set(part, .working)
            try? await Task.sleep(nanoseconds: 420_000_000)
            guard mine == turn else { return }
            sidebarDone(part)
        }

        if waits(.passwords) {
            if credentials == nil {
                set(.passwords, .unlocking)
                let read = await unlock(profiles: true, sidebar: false)
                guard mine == turn else { return }
                switch read.credentials {
                case .success(let c): credentials = c
                case .failure(let error): set(.passwords, .failed(Self.words(for: error)))
                }
            }
            if let credentials { await stage(credentials, mine) }
            guard mine == turn else { return }
        }
        if waits(.extensions) { await bringExtensions(mine) }
    }

    private func apply(_ parts: [ImportPart]) {
        guard let source, let plan else { return }
        var selection = plan.selecting(spaces: parts.contains(.spaces) || parts.contains(.bookmarks) ? pickedSpaces : [], favorites: parts.contains(.favorites))
        if !parts.contains(.favorites) {
            for i in selection.spaces.indices {
                selection.spaces[i].favorites = []
                selection.spaces[i].skipped.removeAll { $0.kind == .favorites }
            }
        }
        let empty = mode.replacesEmptySpaces && !selection.spaces.isEmpty
            ? store.orderedSpaces.filter { store.tabs(under: $0.pinnedContainerID).isEmpty && store.tabs(under: $0.todayContainerID).isEmpty } : []
        let result = store.apply(selection, includeArchive: parts.contains(.archive), includeSettings: parts.contains(.settings), replacing: empty.map(\.id))
        applied = result
        firstSpace = result.spaceIDs.first ?? firstSpace
        // What was typed in the browser's profiles comes with their spaces, so ⌘T completes as it did there (bug-809).
        if source.kind.keepsTypedHistory { store.importTypedHistory(userData: source.dataDir, sources: result.historySources, kind: source.kind) }
        favicons.reset()
    }

    private func sidebarDone(_ part: ImportPart) {
        guard let applied, run?[part] != nil, run?[part]?.state != .done else { return }
        let kind: ImportKind? = [.spaces: .tabs, .bookmarks: .tabs, .favorites: .favorites, .archive: .archive][part]
        run?[part]?.report = kind.map { applied.report[$0] }
        run?[part]?.count = part == .spaces ? applied.spaces : kind.map { applied.report[$0].copied }
        run?[part]?.state = .done
    }

    // MARK: Passwords

    private static func words(for error: Error) -> String {
        if case CredentialImportError.keychainDenied = error { return "Not unlocked" }
        return "Couldn’t be read"
    }

    /// Reads the Keychain secret (macOS asks for the login password) and with it the picked profiles' passwords and cookies,
    /// and Dia's sidebar.
    private func unlock(profiles wanted: Bool, sidebar: Bool) async -> (credentials: Result<ImportedCredentials, Error>, sidebar: Result<ImportPlan, Error>?) {
        guard let source, let service = source.keychainService, let account = source.keychainAccount else { return (.success(ImportedCredentials()), nil) }
        let picked = wanted ? profiles.filter { pickedProfiles.contains($0.id) } : []
        return await Task.detached(priority: .userInitiated) {
            guard let secret = ChromiumCrypto.keychainSecret(service: service, account: account) else {
                PestoLog.note("import: no Keychain secret for \(service)")
                let denied = CredentialImportError.keychainDenied(source.name)
                return (.failure(denied), sidebar ? .failure(denied) : nil)
            }
            PestoLog.note("import: unlocked \(service)\(sidebar ? ", reading the sidebar" : "")")
            let credentials = picked.isEmpty ? .success(ImportedCredentials()) : Result {
                try ChromiumImporter.credentials(browser: source.name, profiles: picked, secret: secret, cookies: true, passwords: true)
            }
            return (credentials, sidebar ? Result { try DiaImporter.plan(secret: secret) } : nil)
        }.value
    }

    /// Kept for the next launch, when they go into Chromium's own files before it starts.
    private func stage(_ credentials: ImportedCredentials, _ mine: Int) async {
        set(.passwords, .working)
        let map = applied?.profiles ?? ImportProfileMap()
        if !credentials.isEmpty {
            let ok = await Task.detached(priority: .userInitiated) { CredentialImport.stage(credentials, profiles: map) }.value
            if ok { staged = true }
            guard mine == turn else {
                run?.needsRestart = needsRestart
                return
            }
            guard ok else { return set(.passwords, .failed("Couldn’t be saved")) }
        }
        set(.passwords, .done, count: credentials.logins.count)
    }

    // MARK: Extensions

    private func bringExtensions(_ mine: Int) async {
        let chosen = extensions.filter { pickedExtensions.contains($0.id) }
        set(.extensions, .working)
        var failed: [String] = []
        for ext in chosen {
            let targets = applied?.profiles.extensionProfiles(sources: ext.sourceProfiles, allFolders: Set(["Default"] + store.profiles.map(\.directoryName)))
            if let targets { PestoLog.note("import: extension \(ext.id) for \(targets.sorted().joined(separator: ", "))") }
            let ok = await Task.detached(priority: .userInitiated) { (try? ExtensionStore.importExtension(ext, profiles: targets)) != nil }.value
            if ok {
                importedExtensions += 1
                store.settings.chromeEngine = true
            } else {
                failed.append(ext.name)
            }
            guard mine == turn else {
                run?.needsRestart = needsRestart
                return
            }
        }
        run?.missingExtensions = failed
        set(.extensions, failed.isEmpty ? .done : .failed("\(chosen.count - failed.count) of \(chosen.count)"), count: chosen.count - failed.count)
    }

    /// Each profile the import used shows the toolbar pins its source profile had; Default first, so its list is in place
    /// before the file exists. After the extensions are in: a reload drops pins of extensions Pesto doesn't have.
    private func seedPinnedExtensions() {
        guard let source, let map = applied?.profiles, map.bindsProfiles else { return }
        for (folder, target) in map.folders.sorted(by: { $0.value == "Default" && $1.value != "Default" }) {
            guard let ids = ExtensionImporter.pinnedIDs(inProfile: source.dataDir.appendingPathComponent(folder, isDirectory: true)) else { continue }
            ExtensionStore.shared.seedPinned(ids, inProfile: target)
        }
    }

    // MARK: Pins

    /// Unless the favorites have a full row already.
    private var offersPins: Bool { store.tabs(under: store.focusedSpace.favoritesContainerID).count < 4 }

    private static let pinCount = 8
    private static let presetPins: [PinCandidate] = [
        PinCandidate(host: "mail.google.com", name: "Gmail", url: "https://mail.google.com/"),
        PinCandidate(host: "calendar.google.com", name: "Calendar", url: "https://calendar.google.com/"),
        PinCandidate(host: "youtube.com", name: "YouTube", url: "https://www.youtube.com/"),
        PinCandidate(host: "github.com", name: "GitHub", url: "https://github.com/"),
        PinCandidate(host: "notion.so", name: "Notion", url: "https://www.notion.so/"),
        PinCandidate(host: "open.spotify.com", name: "Spotify", url: "https://open.spotify.com/"),
        PinCandidate(host: "figma.com", name: "Figma", url: "https://www.figma.com/"),
        PinCandidate(host: "app.slack.com", name: "Slack", url: "https://app.slack.com/"),
    ]

    /// The most visited sites of the browser something came over from, then well-known ones. Without an import only those:
    /// no other browser's history is read unasked (bug-757).
    private func loadPins() {
        guard !pinsLoaded else { return }
        pinsLoaded = true
        let source = run == nil || self.source?.needsExportedFile == true ? nil : self.source, exported = run == nil ? [] : fileTopSites
        let existing = Set(store.tabs(under: store.focusedSpace.favoritesContainerID).compactMap { $0.tab.flatMap { FaviconKey.key(for: $0.url) } })
        pinCandidates = Self.presetPins
        guard source != nil || !exported.isEmpty else { return }
        Task { @MainActor in
            let (sites, icons) = await Task.detached(priority: .userInitiated) { () -> ([TopSite], [String: NSImage]) in
                let sites = exported.isEmpty ? (source?.topSites(limit: 16) ?? []) : exported
                return (sites, source?.favicons(hosts: sites.map(\.host) + Self.presetPins.map(\.host)) ?? [:])
            }.value
            guard page == .pins, pickedPins.isEmpty else { return }
            var seen = Set<String>(), out: [PinCandidate] = []
            for s in sites where out.count < 6 && seen.insert(s.host).inserted && !existing.contains(s.host) {
                out.append(Self.presetPins.first { $0.host == s.host } ?? PinCandidate(host: s.host, name: Self.displayName(s), url: s.url))
            }
            let visited = out.prefix(4).map(\.host)
            for p in Self.presetPins where out.count < Self.pinCount && seen.insert(p.host).inserted { out.append(p) }
            pinIcons = icons
            pinCandidates = out
            pickedPins = Set(visited)
        }
    }

    private static func displayName(_ s: TopSite) -> String {
        let title = s.title.split(whereSeparator: { "|–—-·:".contains($0) }).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        if !title.isEmpty && title.count <= 14 { return title }
        let base = s.host.split(separator: ".").dropLast().last.map(String.init) ?? s.host
        return base.prefix(1).uppercased() + base.dropFirst()
    }

    func pinIcon(_ p: PinCandidate) -> NSImage? { pinIcons[p.host] ?? favicons.image(for: p.url) }
    func toggle(pin host: String) { pickedPins.formSymmetricDifference([host]) }

    private func pin() {
        var plan = ImportPlan(source: "Onboarding")
        let picked = pinCandidates.filter { pickedPins.contains($0.host) }
        plan.favorites = picked.map { ImportedItem(customTitle: $0.name, pageTitle: $0.name, url: $0.url) }
        store.apply(plan, includeArchive: false, includeSettings: false)
        for p in picked { if let icon = pinIcons[p.host], let key = FaviconKey.key(for: p.url) { favicons.store(icon, forKey: key) } }
        next()
    }

    // MARK: Look

    func choose(_ new: SpaceColor) {
        color = new
        var space = store.focusedSpace
        space.theme = new.theme
        store.updateSpace(space)
    }

    var addressBar: AddressBarPlacement {
        get { store.settings.addressBarPlacement }
        set { store.settings.addressBarPlacement = newValue }
    }
    var endTitle: String { mode.endTitle(needsRestart: needsRestart) }
}
