import Foundation

/// The pages of Settings, after Dia's window: the sections down its left, and the pages a row in one of them opens.
public enum SettingsPage: String, CaseIterable, Identifiable, Sendable {
    case general, tabs, toolbar, sidebar, privacy, profiles, extensions, shortcuts, advanced
    // Opened from a row.
    case commandBar
    case previews, tabSwitching, pinnedTabs, links, peek, splitView, littleWindow, containers
    case folders, player, glass
    case blockLists
    case profile
    case memory, data, performance

    public var id: String { rawValue }

    /// The page whose row opens this one; nil for a section of the sidebar.
    public var parent: SettingsPage? {
        switch self {
        case .general, .tabs, .toolbar, .sidebar, .privacy, .profiles, .extensions, .shortcuts, .advanced: return nil
        case .commandBar: return .general
        case .previews, .tabSwitching, .pinnedTabs, .links, .peek, .splitView, .littleWindow, .containers: return .tabs
        case .folders, .player, .glass: return .sidebar
        case .blockLists: return .privacy
        case .profile: return .profiles
        case .memory, .data, .performance: return .advanced
        }
    }

    /// The sidebar's section this page is in.
    public var section: SettingsPage { parent ?? self }

    public static let sections: [SettingsPage] = allCases.filter { $0.parent == nil }

    public var title: String {
        switch self {
        case .general: return "General"
        case .tabs: return "Tabs"
        case .toolbar: return "Toolbar"
        case .sidebar: return "Sidebar"
        case .privacy: return "Privacy"
        case .profiles: return "Profiles"
        case .extensions: return "Extensions"
        case .shortcuts: return "Shortcuts"
        case .advanced: return "Advanced"
        case .commandBar: return "Command Bar"
        case .previews: return "Hover Previews"
        case .tabSwitching: return "Closing and Switching"
        case .pinnedTabs: return "Pinned Tabs"
        case .links: return "Links and Apps"
        case .peek: return "Peek"
        case .splitView: return "Split View"
        case .littleWindow: return "Little Window"
        case .containers: return "Containers"
        case .folders: return "Folders"
        case .player: return "Media Player"
        case .glass: return "Liquid Glass"
        case .blockLists: return "Block Lists"
        case .profile: return "Profile"
        case .memory: return "Memory and Power"
        case .data: return "Data and Sync"
        case .performance: return "Performance"
        }
    }

    /// The SF Symbol of its section in the list.
    public var symbol: String {
        switch section {
        case .tabs: return "square.on.square"
        case .toolbar: return "menubar.rectangle"
        case .sidebar: return "sidebar.left"
        case .privacy: return "hand.raised"
        case .profiles: return "person.2"
        case .extensions: return "puzzlepiece.extension"
        case .shortcuts: return "command"
        case .advanced: return "slider.horizontal.3"
        default: return "gearshape"
        }
    }

    /// "sidebar/folders", or a section's name alone.
    public var path: String { parent.map { "\($0.rawValue)/\(rawValue)" } ?? rawValue }

    /// What the iPhone's "Turn on Sync on your Mac" names, so the two can't drift apart (bug-897).
    public static let syncSwitch = "Sync folder"
}

/// Where Settings has been, for its ‹ and ›: a page, and the profile it shows when it is a profile's.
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

    /// A page is read from its top, but for the one a row was opened from, which is as it was left, and one with a row to light.
    public static func startsAtTop(_ page: SettingsPage, from last: SettingsPage?, lights: Bool) -> Bool {
        !lights && last?.parent != page
    }
}
