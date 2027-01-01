import Foundation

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
