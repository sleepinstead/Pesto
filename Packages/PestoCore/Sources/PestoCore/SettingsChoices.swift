import Foundation

/// Settings ▸ Sidebar ▸ Space header: one menu over the two switches it used to be (`showSpaceHeader`,
/// SherpaScott on Discord; `showSpaceHeaderOnSingleSpace`, Arc's single-space mode). With the first off the second
/// only hid the lone space icon, so two switches read as the same thing twice (10 Dec 2026). Both keys stay
/// in settings.json as they were.
public enum SpaceHeaderChoice: String, CaseIterable, Sendable {
    /// Above the tabs whatever the number of spaces (Pesto's default).
    case always
    /// Arc's single-space mode: with one space, its name and its icon at the bottom go.
    case withTwoOrMoreSpaces
    /// Never above the tabs; the icons at the bottom stay, since they switch spaces.
    case never

    public var title: String {
        switch self {
        case .always: "Always"
        case .withTwoOrMoreSpaces: "With two or more spaces"
        case .never: "Never"
        }
    }

    public init(_ settings: AppSettings) {
        if !settings.showSpaceHeader { self = .never }
        else { self = settings.showSpaceHeaderOnSingleSpace ? .always : .withTwoOrMoreSpaces }
    }

    /// Settings with this choice made. Never leaves the single-space switch as it was, so a lone space's icon
    /// stays or goes as before.
    public func applied(to settings: AppSettings) -> AppSettings {
        var s = settings
        switch self {
        case .always: s.showSpaceHeader = true; s.showSpaceHeaderOnSingleSpace = true
        case .withTwoOrMoreSpaces: s.showSpaceHeader = true; s.showSpaceHeaderOnSingleSpace = false
        case .never: s.showSpaceHeader = false
        }
        return s
    }
}

/// Settings ▸ Sidebar ▸ "Fade tabs that aren’t loaded": one menu over three switches, each ticked on its
/// own (`fadeUnloadedFavorites`, `fadeUnloadedPinnedTabs`, `fadeUnloadedTodayTabs`), named together on the menu's button.
public struct UnloadedTabFadeChoice: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case favorites, pinned, today

        /// The menu's item.
        public var title: String {
            switch self {
            case .favorites: "Favorites"
            case .pinned: "Pinned tabs"
            case .today: "Today tabs"
            }
        }
    }

    public var kinds: Set<Kind>

    public init(_ kinds: Set<Kind>) { self.kinds = kinds }

    public init(_ settings: AppSettings) {
        var k = Set<Kind>()
        if settings.fadeUnloadedFavorites { k.insert(.favorites) }
        if settings.fadeUnloadedPinnedTabs { k.insert(.pinned) }
        if settings.fadeUnloadedTodayTabs { k.insert(.today) }
        kinds = k
    }

    /// The menu's button: what fades, or Off.
    public var title: String {
        switch kinds.count {
        case 0: return "Off"
        case 1: return kinds.first!.title
        case 2:
            let names = Kind.allCases.filter(kinds.contains).map { $0 == .favorites ? "Favorites" : $0 == .pinned ? "Pinned" : "Today" }
            return "\(names[0]) and \(names[1])"
        default: return "Favorites, Pinned and Today"
        }
    }

    public func toggling(_ kind: Kind) -> UnloadedTabFadeChoice {
        var k = kinds
        if k.contains(kind) { k.remove(kind) } else { k.insert(kind) }
        return UnloadedTabFadeChoice(k)
    }

    public func applied(to settings: AppSettings) -> AppSettings {
        var s = settings
        s.fadeUnloadedFavorites = kinds.contains(.favorites)
        s.fadeUnloadedPinnedTabs = kinds.contains(.pinned)
        s.fadeUnloadedTodayTabs = kinds.contains(.today)
        return s
    }
}

/// Settings ▸ General ▸ Page edges: Margin and Edge to edge on one slider, Edge to edge at its zero, as
/// PageMargin already reads it. Both keys stay as they were; going edge to edge keeps the margin for coming back.
public enum PageEdges {
    /// The slider: 0 is Edge to edge, 1–10 the margin.
    public static let range: ClosedRange<Double> = 0...PageMargin.range.upperBound

    /// Where the slider stands.
    public static func value(_ settings: AppSettings) -> Double {
        settings.edgeToEdgeContent ? 0 : PageMargin.clamped(settings.pageMargin)
    }

    /// Settings with the slider moved to `value`.
    public static func applied(_ value: Double, to settings: AppSettings) -> AppSettings {
        var s = settings
        let v = value.isFinite ? value.rounded() : PageMargin.arc
        if v < PageMargin.range.lowerBound {
            s.edgeToEdgeContent = true
        } else {
            s.edgeToEdgeContent = false
            s.pageMargin = PageMargin.clamped(v)
        }
        return s
    }

    /// What the slider's value reads.
    public static func label(_ settings: AppSettings) -> String {
        settings.edgeToEdgeContent ? "Edge to edge" : "\(Int(PageMargin.clamped(settings.pageMargin))) pt"
    }
}
