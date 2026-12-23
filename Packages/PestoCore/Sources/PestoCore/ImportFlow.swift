import CoreGraphics

// What the import window and the first launch show, step by step. The app draws it (UI/Onboarding).

/// Why the window is up.
public enum ImportMode: Equatable, Sendable {
    /// Import from Another Browser…: a card over the browser window.
    case importing
    /// Pesto's first launch: a window of its own, before there is a browser window.
    case firstLaunch
    /// Help ▸ Show Welcome: the first launch again, as a card over the browser window.
    case welcomeAgain

    public var isWelcome: Bool { self != .importing }
    /// What leaves the import: in the welcome there are more pages after it.
    public var leaveTitle: String { isWelcome ? "Skip" : "Cancel" }
    /// A new install starts with one empty space, which only gets in the way of the ones that come over. A space that is
    /// empty later is the person's own.
    public var replacesEmptySpaces: Bool { self == .firstLaunch }
    /// The last page's button: passwords and extensions come in as Pesto starts, which the window that was never up needs no word about.
    public func endTitle(needsRestart: Bool) -> String { needsRestart && self == .welcomeAgain ? "Restart Pesto" : "Start Browsing" }
}

public enum ImportPage: Int, Sendable, CaseIterable {
    case welcome, setup, pick, running, pins, look

    public static func first(_ mode: ImportMode) -> ImportPage { mode.isWelcome ? .welcome : .pick }

    /// The page after this one; nil when the window is done. `offersPins` is false for someone who has a row of favorites.
    public func next(_ mode: ImportMode, offersPins: Bool) -> ImportPage? {
        let tail: ImportPage? = mode.isWelcome ? (offersPins ? .pins : .look) : nil
        switch self {
        case .welcome: return .setup
        case .setup: return .pick
        case .pick, .running: return tail
        case .pins: return .look
        case .look: return nil
        }
    }

    /// Whether Esc, ⌘W and a click beside the card close the window here. The first launch is only gone through, and an
    /// import under way is cancelled first.
    public func closes(_ mode: ImportMode, running: Bool) -> Bool { mode != .firstLaunch && !running }
}

/// Where the import's card stands in the browser window: in the middle, as big as the window lets it be.
public struct ImportPlacement: Equatable, Sendable {
    public static let size = CGSize(width: 720, height: 440)
    public let card: CGRect

    public init(window: CGSize) {
        let margin = SettingsPlacement.margin
        let width = min(Self.size.width, max(0, window.width - 2 * margin)), height = min(Self.size.height, max(0, window.height - 2 * margin))
        card = CGRect(x: ((window.width - width) / 2).rounded(), y: ((window.height - height) / 2).rounded(), width: width, height: height)
    }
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

    public var symbol: String {
        switch self {
        case .spaces: return "square.stack.3d.up.fill"
        case .bookmarks: return "bookmark.fill"
        case .favorites: return "star.fill"
        case .archive: return "archivebox.fill"
        case .passwords: return "key.fill"
        case .extensions: return "puzzlepiece.extension.fill"
        case .settings: return "slider.horizontal.3"
        }
    }

    public var tile: SettingsRow.Tile.Color {
        switch self {
        case .spaces, .bookmarks: return .blue
        case .favorites: return .orange
        case .archive, .settings: return .gray
        case .passwords: return .green
        case .extensions: return .purple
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

extension ImportOffer {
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

    /// The right of the row.
    public var value: String {
        switch state {
        case .waiting, .working, .skipped: return ""
        case .unlocking: return "Waiting for password"
        case .failed(let words): return words
        case .done:
            guard let report, hasLeftOut else { return count.map(String.init) ?? "" }
            // Spaces list the tabs that stayed behind, which their own number doesn't count.
            return part == .spaces || part == .bookmarks ? "\(count.map { "\($0), " } ?? "")\(report.skipped.count) left out" : report.shortSummary
        }
    }
}

/// An import under way or over: its rows, what it says over them and its buttons.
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
    private var stopped = false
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
        stopped = true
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
        if stopped { return "Import stopped" }
        return onlyBookmarks ? "Your bookmarks are in Pesto" : "\(browser) is now in Pesto"
    }

    public var detail: String {
        if !over { return "This takes a moment." }
        if failed != nil { return broughtSome ? "Everything else is in Pesto." : "Nothing has come over yet." }
        if stopped { return "What came over stays in Pesto." }
        if let name = missingExtensions.first {
            return missingExtensions.count == 1 ? "\(name) couldn’t be copied." : "\(name) and \(missingExtensions.count - 1) more couldn’t be copied."
        }
        if restartsHere { return "Restart once to finish." }
        return steps.contains { $0.state == .skipped } ? "The rest stayed behind." : "Everything came over."
    }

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
        if restartsHere { return Button(title: "Restart Pesto", action: .restart) }
        return Button(title: mode.isWelcome ? "Continue" : "Done", action: .done)
    }
}
