import CoreGraphics

// What the import window and the first launch show, step by step. The app draws it (UI/Onboarding).

/// Why the window is up.
public enum ImportMode: Equatable, Sendable {
    /// Import from Another Browser…: over the whole browser window.
    case importing
    /// Pesto's first launch: a window of its own, before there is a browser window.
    case firstLaunch
    /// Help ▸ Show Welcome: the first launch again, beside the browser window.
    case welcomeAgain

    public var isWelcome: Bool { self != .importing }
    /// A new install starts with one empty space, which only gets in the way of the ones that come over. A space that is
    /// empty later is the person's own.
    public var replacesEmptySpaces: Bool { self == .firstLaunch }
    /// The last page's button: passwords and extensions come in as Pesto starts, which the window that was never up needs no word about.
    public func endTitle(needsRestart: Bool) -> String { needsRestart && self == .welcomeAgain ? "Restart Pesto" : "Start Browsing" }
}

/// The pages of the welcome, in their order. The import from the menu has its three: `pick`, `bring` and `running`.
public enum ImportPage: Int, Sendable, CaseIterable {
    case welcome, spaces, privacy, alone
    /// Which browser, what of it, and on its way.
    case pick, bring, running
    case setup, pins, color, address, ready

    public static func first(_ mode: ImportMode) -> ImportPage { mode.isWelcome ? .welcome : .pick }

    /// The page after this one; nil when the window is done. `offersPins` is false for someone who has a row of favorites.
    public func next(_ mode: ImportMode, offersPins: Bool) -> ImportPage? {
        guard mode.isWelcome else { return nil }
        if self == .setup, !offersPins { return .color }
        return ImportPage(rawValue: rawValue + 1)
    }

    /// The page Back goes to; nil where there is no Back. From Set up it is the browsers, past an import that is over.
    public func back(offersPins: Bool) -> ImportPage? {
        switch self {
        case .welcome: return nil
        case .setup: return .pick
        case .color: return offersPins ? .pins : .setup
        default: return ImportPage(rawValue: rawValue - 1)
        }
    }

    /// Skip intro is on it: the pages that tell about Pesto and ask nothing.
    public var isIntro: Bool { [.spaces, .privacy, .alone].contains(self) }
    /// What Skip goes to: past the intro, or past the import.
    public static let afterIntro = ImportPage.pick, afterImport = ImportPage.setup

    /// Which of the dots at the top is this page's: the import's three share one. nil on the first and the last page.
    public func dot(offersPins: Bool) -> Int? {
        switch self {
        case .welcome, .ready: return nil
        case .spaces, .privacy, .alone: return rawValue - 1
        case .pick, .bring, .running: return 3
        case .setup: return 4
        case .pins: return 5
        case .color, .address: return rawValue - Self.color.rawValue + (offersPins ? 6 : 5)
        }
    }
    public static func dots(offersPins: Bool) -> Int { offersPins ? 8 : 7 }

    /// Whether Esc, ⌘W and a click beside the card close the window here. The first launch is only gone through, and an
    /// import under way is cancelled first.
    public func closes(_ mode: ImportMode, running: Bool) -> Bool { mode != .firstLaunch && !running }
}

// MARK: - What comes over

public enum ImportPart: String, CaseIterable, Sendable {
    case spaces, bookmarks, favorites, archive, passwords, extensions, settings

    public var title: String {
        switch self {
        case .spaces: return "Spaces"
        case .bookmarks: return "Bookmarks"
        case .favorites: return "Favorites"
        case .archive: return "Archived Tabs"
        case .passwords: return "Passwords and Sign-ins"
        case .extensions: return "Extensions"
        case .settings: return "Settings"
        }
    }
}

/// One line of "Bring over from Arc".
public struct ImportRow: Equatable, Sendable {
    public enum Control: Equatable, Sendable {
        /// Its value and a button that opens the list.
        case choose
        case toggle(Bool)
        /// A file to pick first; true once there is one.
        case file(Bool)
    }
    public let part: ImportPart
    public var detail = ""
    public var value = ""
    public var control: Control

    public init(part: ImportPart, detail: String = "", value: String = "", control: Control) {
        self.part = part
        self.detail = detail
        self.value = value
        self.control = control
    }
}

/// What the picked browser has, and how much of it is chosen.
public struct ImportOffer: Equatable, Sendable {
    /// Some of a list.
    public struct Some: Equatable, Sendable {
        public var picked: Int
        public var all: Int
        public init(picked: Int, all: Int) {
            self.picked = picked
            self.all = all
        }
        /// "All 5", "2 of 5", "None"; a list of one is on or off.
        public var words: String { picked == 0 ? "None" : all == 1 ? "1" : picked == all ? "All \(all)" : "\(picked) of \(all)" }
    }
    public enum Passwords: Equatable, Sendable {
        case none
        /// In the browser's own files, behind the Keychain: a profile each.
        case keychain(Some)
        /// Firefox and Zen: from the file they export. nil until there is one.
        case file(count: Int?, name: String)
    }

    public var browser: String
    public var spaces = Some(picked: 0, all: 0)
    /// Dia encrypts its sidebar with the passwords' key: what is in it shows once macOS has let Pesto read it. Whether it is
    /// chosen; nil for a browser that keeps its sidebar open.
    public var lockedSidebar: Bool?
    public var favorites = 0
    public var archive = 0
    public var hasSettings = false
    public var passwords = Passwords.none
    public var extensions = Some(picked: 0, all: 0)
    /// What is switched off.
    public var off: Set<ImportPart> = []

    public init(browser: String) { self.browser = browser }

    private static let asks = "macOS asks for your password"

    public var rows: [ImportRow] {
        var rows: [ImportRow] = []
        if let locked = lockedSidebar {
            rows.append(ImportRow(part: .spaces, detail: Self.asks, control: .toggle(locked)))
        } else {
            if spaces.all > 0 { rows.append(ImportRow(part: .spaces, value: spaces.words, control: .choose)) }
            if favorites > 0 { rows.append(ImportRow(part: .favorites, value: String(favorites), control: .toggle(!off.contains(.favorites)))) }
            if archive > 0 { rows.append(ImportRow(part: .archive, value: String(archive), control: .toggle(!off.contains(.archive)))) }
        }
        switch passwords {
        case .none: break
        case .keychain(let profiles) where profiles.all > 1:
            rows.append(ImportRow(part: .passwords, detail: Self.asks, value: profiles.words, control: .choose))
        case .keychain(let profiles):
            if profiles.all == 1 { rows.append(ImportRow(part: .passwords, detail: Self.asks, control: .toggle(profiles.picked == 1))) }
        case .file(let count, let name):
            rows.append(ImportRow(part: .passwords, detail: count == nil ? "Export them from \(browser) first" : name, value: count.map(String.init) ?? "",
                                  control: .file(count != nil)))
        }
        if extensions.all > 0 { rows.append(ImportRow(part: .extensions, value: extensions.words, control: .choose)) }
        if lockedSidebar == nil, hasSettings { rows.append(ImportRow(part: .settings, control: .toggle(!off.contains(.settings)))) }
        return rows
    }

    /// The parts an import brings now, in the order they are shown.
    public var chosen: [ImportPart] {
        rows.filter { row in
            switch row.control {
            case .toggle(let on), .file(let on): return on
            case .choose:
                switch row.part {
                case .spaces: return spaces.picked > 0
                case .extensions: return extensions.picked > 0
                default:
                    if case .keychain(let profiles) = passwords { return profiles.picked > 0 }
                    return false
                }
            }
        }.map(\.part)
    }
}

/// "What should come over?": the offer on up to three cards, each on or off.
public struct ImportCard: Equatable, Sendable {
    public enum Kind: Sendable { case spaces, passwords, extensions }
    public let kind: Kind
    public let detail: String
    public let isOn: Bool
    public var title: String { (kind == .spaces ? ImportPart.spaces : kind == .passwords ? .passwords : .extensions).title }
    public init(kind: Kind, detail: String, isOn: Bool) { (self.kind, self.detail, self.isOn) = (kind, detail, isOn) }
    /// The sidebar's parts go with its spaces.
    public static let sidebar: [ImportPart] = [.spaces, .favorites, .archive, .settings]
}

extension ImportOffer {
    /// `tabs` are those of the picked spaces.
    public func cards(tabs: Int) -> [ImportCard] {
        let rows = rows, chosen = Set(chosen), asks = "macOS asks first"
        func count(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }
        var cards: [ImportCard] = []
        if rows.contains(where: { ImportCard.sidebar.contains($0.part) }) {
            let words = lockedSidebar != nil ? asks : spaces.all == 0 ? count(favorites, "favorite") : "\(count(spaces.all, "space")), \(count(tabs, "tab"))"
            cards.append(ImportCard(kind: .spaces, detail: words, isOn: !chosen.isDisjoint(with: ImportCard.sidebar)))
        }
        if rows.contains(where: { $0.part == .passwords }) {
            var words = asks
            if case .file(let picked, let name) = passwords { words = picked == nil ? "Choose the exported file" : name }
            cards.append(ImportCard(kind: .passwords, detail: words, isOn: chosen.contains(.passwords)))
        }
        if extensions.all > 0 { cards.append(ImportCard(kind: .extensions, detail: extensions.words, isOn: extensions.picked > 0)) }
        return cards
    }

    /// What goes with the spaces, in their list.
    public var alongside: [ImportRow] { rows.filter { [.favorites, .archive, .settings].contains($0.part) } }

    /// What a card's list says it has picked, where there is more than one thing to pick from; nil where there is no list.
    public func listWords(_ kind: ImportCard.Kind) -> String? {
        switch kind {
        case .spaces:
            guard lockedSidebar == nil, spaces.all + alongside.count > 1 else { return nil }
            // Off altogether the spaces' own words say it; on for its favorites alone they would not.
            let others = alongside.filter { $0.control == .toggle(true) }
            return spaces.picked == 0 && !others.isEmpty ? (others.count == 1 ? "Only \(others[0].part.title)" : "No spaces") : spaces.words
        case .passwords:
            if case .keychain(let profiles) = passwords, profiles.all > 1 { return profiles.words }
            return nil
        case .extensions: return extensions.all > 1 ? extensions.words : nil
        }
    }

    /// "214 bookmarks and 142 passwords", what a picked file holds.
    public static func fileWords(bookmarks: Int, passwords: Int) -> String {
        let words = [(bookmarks, "bookmark"), (passwords, "password")].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }
        return words.isEmpty ? "Nothing to bring over" : words.joined(separator: " and ")
    }
}

// MARK: - While it comes over

public struct ImportStep: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case waiting, working
        /// macOS asks for the login password.
        case unlocking
        case done
        /// With what the row says ("Not unlocked").
        case failed(String)
        /// Failed, and left at that.
        case skipped
    }
    public let part: ImportPart
    public var state = State.waiting
    /// How much came over.
    public var count: Int?
    /// What stayed behind: the row opens its list.
    public var report: ImportReport?

    public init(_ part: ImportPart, state: State = .waiting, count: Int? = nil, report: ImportReport? = nil) {
        self.part = part
        self.state = state
        self.count = count
        self.report = report
    }

    public var hasLeftOut: Bool { state == .done && report?.skipped.isEmpty == false }
}

/// An import under way or over: its steps, what it says and its buttons.
public struct ImportRun: Equatable, Sendable {
    public enum Action: Equatable, Sendable { case cancel, later, restart, done, skip, retry }
    public struct Button: Equatable, Sendable {
        public let title: String
        public let action: Action
    }

    public let browser: String
    public let mode: ImportMode
    public var steps: [ImportStep]
    /// Passwords and extensions come in as Pesto starts.
    public var needsRestart = false
    /// Extensions that could not be copied, by name.
    public var missingExtensions: [String] = []
    /// Cancelled with something in already.
    public private(set) var wasStopped = false
    private var over = false

    public init(browser: String, mode: ImportMode, parts: [ImportPart]) {
        self.browser = browser
        self.mode = mode
        steps = parts.map { ImportStep($0) }
    }

    public var isOver: Bool { over }
    public var isRunning: Bool { !over }
    /// The one that failed and can be tried again: the passwords, or a sidebar behind them.
    public var failed: ImportStep? { over ? steps.first { if case .failed = $0.state { return $0.part != .extensions } else { return false } } : nil }
    private var broughtSome: Bool { steps.contains { $0.state == .done } }
    private var onlyBookmarks: Bool { browser == "Bookmarks File" }

    // MARK: Going on

    public subscript(part: ImportPart) -> ImportStep? {
        get { steps.first { $0.part == part } }
        set { if let newValue, let i = steps.firstIndex(where: { $0.part == part }) { steps[i] = newValue } }
    }
    /// What the password brought to light goes right after the spaces.
    public mutating func add(_ parts: [ImportPart]) {
        let new = parts.filter { self[$0] == nil }.map { ImportStep($0) }
        steps.insert(contentsOf: new, at: (steps.firstIndex { $0.part == .spaces } ?? -1) + 1)
    }
    public mutating func finish() { over = true }
    /// Cancelled: what is in stays, the rest doesn't come. False when nothing has come over yet, and the import is as if it
    /// had not begun.
    public mutating func stop() -> Bool {
        guard broughtSome else { return false }
        for i in steps.indices where steps[i].state != .done { steps[i].state = .waiting }
        wasStopped = true
        over = true
        return true
    }
    /// Try Again: the failed one and what waited behind it.
    public mutating func retry() {
        for i in steps.indices { if case .failed = steps[i].state, steps[i].part != .extensions { steps[i].state = .waiting } }
        over = false
    }
    /// Skip after a failure.
    public mutating func skipFailed() {
        for i in steps.indices { if case .failed = steps[i].state, steps[i].part != .extensions { steps[i].state = .skipped } }
    }

    // MARK: What it says

    /// How far the line is, 0 to 1: a step counts from the moment it begins.
    public var progress: Double {
        guard !over, !steps.isEmpty else { return 1 }
        let done = Double(steps.filter { $0.state != .waiting && $0.state != .working && $0.state != .unlocking }.count)
        let begun = steps.contains { $0.state == .working || $0.state == .unlocking }
        return (done + (begun ? 0.35 : 0)) / Double(steps.count)
    }

    public var title: String {
        if !over { return onlyBookmarks ? "Importing your bookmarks" : "Importing from \(browser)" }
        if let failed { return failed.part == .passwords ? "Passwords didn’t come over" : "Spaces didn’t come over" }
        if wasStopped { return "Import stopped" }
        return onlyBookmarks ? "Your bookmarks are in Pesto" : "\(browser) is now in Pesto"
    }

    public var detail: String {
        if !over { return now }
        if let failed {
            var why = ""
            if case .failed(let words) = failed.state { why = words == Self.locked ? "\(browser) wasn’t unlocked. " : "They \(words.prefix(1).lowercased() + words.dropFirst()). " }
            return why + (broughtSome ? "Everything else is in Pesto." : "Nothing has come over yet.")
        }
        if wasStopped { return "What came over stays in Pesto." }
        if let name = missingExtensions.first {
            return missingExtensions.count == 1 ? "\(name) couldn’t be copied." : "\(name) and \(missingExtensions.count - 1) more couldn’t be copied."
        }
        if restartsHere {
            let new = [ImportPart.passwords, .extensions].filter { self[$0]?.state == .done && self[$0]?.count != 0 }.map(\.rawValue)
            return new.isEmpty ? "Restart once to finish." : "Restart once to turn on your \(new.joined(separator: " and "))."
        }
        if !leftOut.isEmpty { return leftOut.count == 1 ? "One thing stayed behind." : "\(leftOut.count) things stayed behind." }
        return steps.contains { $0.state == .skipped } ? "The rest stayed behind." : "Everything came over."
    }
    /// What a step says whose browser macOS wasn't allowed to unlock.
    public static let locked = "Not unlocked"

    /// What is coming over now.
    private var now: String {
        let step = steps.first { $0.state == .working || $0.state == .unlocking } ?? steps.first { $0.state == .waiting }
            // Settings came with the spaces.
            ?? steps.last { $0.part != .settings } ?? steps.last
        guard let step else { return "" }
        if step.state == .unlocking { return "macOS asks for your password" }
        switch step.part {
        case .spaces: return "Spaces and tabs"
        case .archive: return "Archived tabs"
        case .passwords: return "Passwords and sign-ins"
        default: return step.part.title
        }
    }

    /// What stayed behind of all of it, for one list.
    public var leftOut: [ImportSkip] { over ? steps.filter(\.hasLeftOut).flatMap { $0.report?.skipped ?? [] } : [] }

    /// The welcome goes on to its next page, and Pesto restarts at its end.
    private var restartsHere: Bool { needsRestart && !mode.isWelcome }

    /// The one Esc presses.
    public var leave: Button? {
        if !over { return Button(title: "Cancel", action: .cancel) }
        if failed != nil { return Button(title: "Skip", action: .skip) }
        return restartsHere ? Button(title: "Later", action: .later) : nil
    }
    /// The one Return presses.
    public var main: Button? {
        if !over { return nil }
        if failed != nil { return Button(title: "Try Again", action: .retry) }
        if restartsHere { return Button(title: "Restart", action: .restart) }
        return Button(title: mode.isWelcome ? "Continue" : "Done", action: .done)
    }
}
