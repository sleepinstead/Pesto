import Foundation

/// Settings ▸ Sidebar ▸ Sidebar Buttons: what each of the sidebar's own buttons is. The toolbar has its own (ToolbarOptions), and
/// neither changes the other.
public struct SidebarButtons: Codable, Equatable, Sendable {
    /// The places whose button can be another one.
    public enum Spot: String, CaseIterable, Sendable {
        case topRight, bottomLeft, bottomRight

        public var title: String {
            switch self {
            case .topRight: return "Top right"
            case .bottomLeft: return "Bottom left"
            case .bottomRight: return "Bottom right"
            }
        }
    }

    public enum Item: String, Codable, CaseIterable, Sendable {
        case search, profiles, downloads, newTab, settings, history, extensions, capture, incognitoWindow, nothing

        public var title: String {
            switch self {
            case .search: return "Search"
            case .profiles: return "Profiles"
            case .downloads: return "Downloads"
            case .newTab: return "New Tab"
            case .settings: return "Settings"
            case .history: return "History"
            case .extensions: return "Extensions"
            case .capture: return "Capture"
            case .incognitoWindow: return "New Incognito Window"
            case .nothing: return "Nothing"
            }
        }

        public var symbol: String? {
            switch self {
            case .search: return "magnifyingglass"
            case .profiles: return "person.crop.circle"
            case .downloads: return "arrow.down.circle"
            case .newTab: return "square.and.pencil"
            case .settings: return "gearshape"
            case .history: return "clock"
            case .extensions: return "puzzlepiece.extension"
            case .capture: return "camera"
            case .incognitoWindow: return "sunglasses.fill"
            case .nothing: return nil
            }
        }

        /// The command it stands for, whose keys its tooltip shows; nil for Profiles, which lists them.
        public var action: String? {
            switch self {
            case .profiles, .nothing: return nil
            case .search: return "searchTabs"
            case .downloads: return "viewDownloads"
            case .newTab: return "newTab"
            case .settings: return "settings"
            case .history: return HistoryPage.action
            case .extensions: return "openExtensions"
            case .capture: return "capturePage"
            case .incognitoWindow: return "newIncognitoWindow"
            }
        }

        /// An incognito or Blank Window stays on its own tabs: it has no profiles to change to.
        public func isShown(standalone: Bool) -> Bool { self != .nothing && !(self == .profiles && standalone) }
    }

    /// The buttons of the top row that show or don't.
    public enum Fixed: String, Codable, CaseIterable, Sendable {
        case sidebar, back, forward, refresh
        public static let navigation: [Fixed] = [.back, .forward, .refresh]
        public var title: String { self == .sidebar ? "Sidebar button" : rawValue.capitalized }
    }

    private var topRight = Item.search
    private var bottomLeft = Item.profiles
    private var bottomRight = Item.downloads
    private var hidden: Set<Fixed> = []

    public init() {}

    private enum CodingKeys: String, CodingKey { case topRight, bottomLeft, bottomRight, hidden }

    /// A value this version doesn't know is left out, never the whole file.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        topRight = (try? c.decode(Item.self, forKey: .topRight)) ?? topRight
        bottomLeft = (try? c.decode(Item.self, forKey: .bottomLeft)) ?? bottomLeft
        bottomRight = (try? c.decode(Item.self, forKey: .bottomRight)) ?? bottomRight
        hidden = Set(((try? c.decode([String].self, forKey: .hidden)) ?? []).compactMap(Fixed.init))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(topRight, forKey: .topRight)
        try c.encode(bottomLeft, forKey: .bottomLeft)
        try c.encode(bottomRight, forKey: .bottomRight)
        // A set has no order of its own: the file would change at every save.
        try c.encode(Fixed.allCases.filter(hidden.contains), forKey: .hidden)
    }

    private static func path(_ spot: Spot) -> WritableKeyPath<SidebarButtons, Item> {
        switch spot {
        case .topRight: return \.topRight
        case .bottomLeft: return \.bottomLeft
        case .bottomRight: return \.bottomRight
        }
    }

    public subscript(spot: Spot) -> Item { self[keyPath: Self.path(spot)] }

    /// Puts `item` at `spot`. One that was elsewhere changes places with what was here, so no button is there twice.
    public mutating func set(_ item: Item, at spot: Spot) {
        let was = self[spot]
        if item != .nothing, let other = Spot.allCases.first(where: { $0 != spot && self[$0] == item }) { self[keyPath: Self.path(other)] = was }
        self[keyPath: Self.path(spot)] = item
    }

    public func has(_ item: Item) -> Bool { Spot.allCases.contains { self[$0] == item } }

    public func shows(_ button: Fixed) -> Bool { !hidden.contains(button) }

    public mutating func set(_ button: Fixed, shown: Bool) {
        if shown { hidden.remove(button) } else { hidden.insert(button) }
    }

    public var showsNavigation: Bool { Fixed.navigation.contains(where: shows) }
}
