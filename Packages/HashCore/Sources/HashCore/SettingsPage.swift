import Foundation

/// The pages of Settings, after Dia's window: the sections down its left, and the pages a row in one of them opens.
public enum SettingsPage: String, CaseIterable, Identifiable, Sendable {
    case general, appearance, sidebar, toolbar, tabs, links, profiles, downloads, privacy, extensions, shortcuts, advanced
    // Opened from a row.
    case sidebarButtons
    case toolbarButtons
    case tabSwitching, previews, splitView, containers
    case peek, littleWindow
    case blockLists
    case profile
    case data, performance

    public var id: String { rawValue }

    /// The page whose row opens this one; nil for a section of the sidebar.
    public var parent: SettingsPage? {
        switch self {
        case .general, .appearance, .sidebar, .toolbar, .tabs, .links, .profiles, .downloads, .privacy, .extensions, .shortcuts, .advanced: return nil
        case .sidebarButtons: return .sidebar
        case .toolbarButtons: return .toolbar
        case .tabSwitching, .previews, .splitView, .containers: return .tabs
        case .peek, .littleWindow: return .links
        case .blockLists: return .privacy
        case .profile: return .profiles
        case .data, .performance: return .advanced
        }
    }

    /// The sidebar's section this page is in.
    public var section: SettingsPage { parent ?? self }

    public static let sections: [SettingsPage] = allCases.filter { $0.parent == nil }
    /// Where a space goes in the list, as in Dia's: the app, the window, what is yours, and the rest.
    public static let groups: [Int] = [SettingsPage.sidebar, .profiles, .extensions].compactMap(sections.firstIndex)

    public var title: String {
        switch self {
        case .general: return "General"
        case .appearance: return "Appearance"
        case .tabs: return "Tabs"
        case .toolbar: return "Toolbar"
        case .sidebar: return "Sidebar"
        case .downloads: return "Downloads"
        case .privacy: return "Privacy"
        case .profiles: return "Profiles"
        case .extensions: return "Extensions"
        case .shortcuts: return "Shortcuts"
        case .advanced: return "Advanced"
        case .sidebarButtons: return "Sidebar Buttons"
        case .toolbarButtons: return "Toolbar Buttons"
        case .previews: return "Hover Previews"
        case .tabSwitching: return "Closing and Switching"
        case .links: return "Links"
        case .peek: return "Peek"
        case .splitView: return "Split View"
        case .littleWindow: return "Little Window"
        case .containers: return "Containers"
        case .blockLists: return "Block Lists"
        case .profile: return "Profile"
        case .data: return "Data and Sync"
        case .performance: return "Performance"
        }
    }

    /// The pages Settings builds before anyone opens it, so each comes up at once. Not one profile's, which none is
    /// picked for, nor Performance, which measures while it is there.
    public static let madeAhead: [SettingsPage] = allCases.filter { ![.profile, .performance].contains($0) }

    /// The SF Symbol of its section in the list.
    public var symbol: String {
        switch section {
        case .appearance: return "circle.lefthalf.filled"
        case .tabs: return "square.on.square"
        case .links: return "link"
        case .toolbar: return "menubar.rectangle"
        case .sidebar: return "sidebar.left"
        case .downloads: return "arrow.down.circle"
        case .privacy: return "hand.raised"
        case .profiles: return "person.2"
        case .extensions: return "puzzlepiece.extension"
        case .shortcuts: return "command"
        case .advanced: return "slider.horizontal.3"
        default: return "gearshape"
        }
    }

    /// "links/peek", or a section's name alone.
    public var path: String { parent.map { "\($0.rawValue)/\(rawValue)" } ?? rawValue }

    /// What the iPhone's "Turn on Sync on your Mac" names, so the two can't drift apart (bug-897).
    public static let syncSwitch = "Sync folder"
}

/// Where Settings has been, for its ‹ and ›: a page, and the profile it shows when it is one's.
public struct SettingsHistory: Equatable, Sendable {
    public struct Stop: Equatable, Sendable {
        public var page: SettingsPage
        public var profile: UUID?
        public init(_ page: SettingsPage, profile: UUID? = nil) {
            self.page = page
            self.profile = profile
        }
    }

    public private(set) var current: Stop
    private var past: [Stop] = []
    private var future: [Stop] = []

    public init(_ page: SettingsPage = .general) { current = Stop(page) }

    public var canGoBack: Bool { !past.isEmpty }
    public var canGoForward: Bool { !future.isEmpty }

    public mutating func open(_ stop: Stop) {
        guard stop != current else { return }
        past.append(current)
        future = []
        current = stop
    }

    public mutating func back() {
        guard let last = past.popLast() else { return }
        future.append(current)
        current = last
    }

    public mutating func forward() {
        guard let next = future.popLast() else { return }
        past.append(current)
        current = next
    }

    /// A profile was deleted: its page is no longer among them, and the list of profiles comes in its place.
    public mutating func forget(profile id: UUID) {
        if current.profile == id { current = Stop(.profiles) }
        func kept(_ stops: [Stop]) -> [Stop] {
            var out: [Stop] = []
            for s in stops where s.profile != id && s != out.last { out.append(s) }
            if out.last == current { out.removeLast() }
            return out
        }
        past = kept(past)
        future = kept(future)
    }

    /// A page is read from its top, but for the one a row was opened from, which is as it was left, and one with a row to light.
    public static func startsAtTop(_ page: SettingsPage, from last: SettingsPage?, lights: Bool) -> Bool {
        !lights && last?.parent != page
    }
}
