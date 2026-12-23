import Foundation
import CoreGraphics

/// What the home page can show besides its search, each switched on or off in Customize New Tab (HomePageChoices), in its
/// order there. The Default Browser bar isn't one: it goes with its ×.
public enum HomeExtra: String, CaseIterable, Sendable {
    /// Pesto's arch over the search.
    case logo
    /// The time, large, over everything.
    case clock
    /// "Good afternoon" and the space's name over the mark.
    case greeting
    /// The New Note tile under the search, where the sites would be.
    case note
    /// A shortcut to learn, at the page's foot.
    case tips
    /// The row of site cards under the search: × on hover hides one, a card can be dragged into place.
    case sites

    public var title: String {
        switch self {
        case .logo: "Pesto Logo"
        case .clock: "Clock"
        case .greeting: "Greeting"
        case .note: "New Note"
        case .tips: "Shortcut Tips"
        case .sites: "Sites"
        }
    }

    public var symbol: String {
        switch self {
        case .logo: "triangle"
        case .clock: "clock"
        case .greeting: "hand.wave"
        case .note: "note.text"
        case .tips: "keyboard"
        case .sites: "square.grid.2x2"
        }
    }
}

/// The home page's clock: the time as the Mac writes it, and when it next changes.
public enum HomeClock {
    public static func text(_ date: Date, locale: Locale = .autoupdatingCurrent, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.locale = locale
        style.timeZone = timeZone
        return date.formatted(style)
    }

    /// Seconds from `date` to the next minute, never none: a timer set for it fires in the minute after.
    public static func untilNextMinute(_ date: Date) -> TimeInterval {
        let into = date.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
        return 60 - (into < 0 ? into + 60 : into)
    }
}

/// What stands over the home page's search: the clock, the greeting and the space's name, down to the mark, or to the
/// search where the mark is off.
public enum HomeHeader {
    /// The tops of each, from their heights (0: not shown), in a card's top-left coordinates. The clock goes first on a
    /// short card, then the greeting and the name together.
    public static func tops(barTop: CGFloat, logo: Bool, name: CGFloat, greeting: CGFloat, clock: CGFloat) -> (name: CGFloat?, greeting: CGFloat?, clock: CGFloat?) {
        let edge: CGFloat = 8
        var y = barTop - (logo ? HomeMark.gapToBar + HomeMark.height + 16 : 28)
        var tops: (name: CGFloat?, greeting: CGFloat?, clock: CGFloat?) = (nil, nil, nil)
        if greeting > 0 {
            let nameTop = y - name, greetingTop = nameTop - (name > 0 ? 2 : 0) - greeting
            if greetingTop >= edge {
                tops.greeting = greetingTop
                if name > 0 { tops.name = nameTop }
                y = greetingTop - 2
            }
        }
        if clock > 0, y - clock >= edge { tops.clock = y - clock }
        return tops
    }
}

/// The Default Browser bar at the page's foot (after Dia's "Dia works best as your default browser" bar, which the owner
/// picked, 10 Dec 2026): it asks while another browser opens the Mac's links, offers a week's try, and when the week is
/// up asks whether to keep Pesto or go back.
public enum HomeDefaultBrowser {
    public static let trialDays = 7

    public enum Bar: Equatable, Sendable {
        case none
        /// Another browser has the links: Try It for a Week, Set Pesto as Default.
        case ask
        /// A week's try is up with Pesto still the default: keep it, or switch back to `previous` (its name, if known).
        case trialEnded(previous: String?)
    }

    /// Its × (and Switch Back) puts it away for this long; it can't be switched off (10 Dec 2026).
    public static let snoozeDays = 7

    /// - Parameter snoozedUntil: when its × (or Switch Back) stops keeping it away.
    public static func bar(isDefault: Bool, snoozedUntil: Date?, trial: DefaultBrowserTrial?, previousName: String?, now: Date) -> Bar {
        if let trial, isDefault {
            let ends = trial.started.addingTimeInterval(TimeInterval(trialDays) * 24 * 60 * 60)
            return now.isAtOrAfter(ends) ? .trialEnded(previous: previousName) : .none
        }
        if isDefault { return .none }
        if let snoozedUntil, !now.isAtOrAfter(snoozedUntil) { return .none }
        return .ask
    }

    /// When a × pressed at `now` lets it ask again.
    public static func snooze(from now: Date) -> Date { now.addingTimeInterval(TimeInterval(snoozeDays) * 24 * 60 * 60) }

    public static let tryLabel = "Try It for a Week"
    public static let setLabel = "Set Pesto as Default"

    /// The button that goes back to the other browser, by its short name ("Google Chrome" is "Chrome").
    public static func switchBackLabel(previous: String?) -> String {
        var name = previous?.trimmingCharacters(in: .whitespaces) ?? ""
        for maker in ["Google ", "Microsoft "] where name.hasPrefix(maker) && name.count > maker.count { name.removeFirst(maker.count) }
        if name.hasSuffix(" Browser") && name.count > 8 { name.removeLast(8) }
        return name.isEmpty ? "Switch Back" : "Switch Back to \(name)"
    }

    public static let keepLabel = "Keep Pesto"
}

/// The greeting over the mark.
public enum HomeGreeting {
    /// By the hour on the Mac's clock: morning from 5, afternoon from 12, evening from 18, night from 23.
    public static func text(hour: Int) -> String {
        switch hour {
        case 5..<12: "Good morning"
        case 12..<18: "Good afternoon"
        case 18..<23: "Good evening"
        default: "Good night"
        }
    }
}

extension RiseLayout {
    /// Between the extras under the sites.
    public static let extrasGap: CGFloat = 12

    /// Where each extra under the sites goes (its top), one under another from `top`, centred by the caller; nil for
    /// one with no room above `bottom`, and for every one after it, so nothing shows out of order.
    public static func stack(heights: [CGFloat], top: CGFloat, bottom: CGFloat, gap: CGFloat = extrasGap) -> [CGFloat?] {
        var y = top
        var full = false
        return heights.map { h in
            guard !full, y + h <= bottom else { full = true; return nil }
            defer { y += h + gap }
            return y
        }
    }
}

/// The shortcut tip at the page's foot.
public enum HomeTips {
    /// Shortcuts worth learning early, as action ids (KeyBindings) and what they do, said after the keys.
    public static let all: [(action: String, text: String)] = [
        // The owner's pick, 10 Dec 2026: the sidebar first; split view, recent tab, capture and meetings left out.
        ("toggleSidebar", "shows or hides the sidebar"),
        ("newLittleWindow", "opens a Little Window"),
        ("reopenClosedTab", "brings back the tab you closed"),
        ("copyURL", "copies the page's link"),
        ("nextSpace", "goes to the next space"),
        ("pinTab", "pins a tab"),
        ("pasteAndGo", "opens the link you copied"),
        ("pictureInPicture", "floats the video over every window"),
    ]

    /// The tip for the `count`th time the page showed, among those whose action has a shortcut (`keys` gives it).
    /// `keys` gives an action's shortcut in whatever form the page shows it (its key caps), nil for one without.
    public static func tip<Keys>(_ count: Int, keys: (String) -> Keys?) -> (keys: Keys, text: String)? {
        let usable = all.compactMap { t in keys(t.action).map { (keys: $0, text: t.text) } }
        guard !usable.isEmpty else { return nil }
        return usable[((count % usable.count) + usable.count) % usable.count]
    }
}

/// The site cards with some pinned.
public enum HomeSites {
    /// The pinned sites first, in the order they were pinned, then the most visited not already there or hidden, to
    /// `limit` in all.
    /// `order` is the row as it was last dragged into place (hosts): those cards keep their places, in that order, ahead
    /// of the rest, which follow as above; a host in it that's no longer a candidate is passed over.
    public static func arrange(top: [FrequentSites.Site], pinned: [FrequentSites.Site], hidden: [String],
                               order: [String] = [], limit: Int = FrequentSites.limit) -> [FrequentSites.Site] {
        let shownPins = pinned.filter { !hidden.contains($0.host) }
        let pinnedHosts = Set(shownPins.map(\.host))
        let candidates = shownPins + top.filter { !pinnedHosts.contains($0.host) && !hidden.contains($0.host) }
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        let sorted = candidates.enumerated().sorted {
            (rank[$0.element.host] ?? Int.max, $0.offset) < (rank[$1.element.host] ?? Int.max, $1.offset)
        }
        return Array(sorted.map(\.element).prefix(limit))
    }

    /// The row the page shows (11 Dec 2026): only the sites added (Add Website…, a card's Edit…), never filled up
    /// from the most visited, so nothing shows until one is added. Those dragged into place (`order`) keep their places;
    /// RiseLayout.siteFrames centres however many there are.
    public static func row(added: [FrequentSites.Site], order: [String] = [], limit: Int = FrequentSites.limit) -> [FrequentSites.Site] {
        arrange(top: [], pinned: added, hidden: [], order: order, limit: limit)
    }

    /// A card's Edit…: `old` becomes `new` where it was in `row` (the hosts on screen, left to right), pinned in
    /// `old`'s place among the pins (or added to them). When the host changed, `old`'s host is hidden so its visits
    /// don't bring it back, and `new`'s is shown again if it was hidden.
    public static func edit(_ old: FrequentSites.Site, to new: FrequentSites.Site, row: [String], pinned: [FrequentSites.Site],
                            hidden: [String]) -> (pinned: [FrequentSites.Site], order: [String], hidden: [String]) {
        var pins = pinned.filter { $0.host != new.host || $0.host == old.host }
        if let i = pins.firstIndex(where: { $0.host == old.host }) { pins[i] = new } else { pins.append(new) }
        var order: [String] = []
        for h in row.map({ $0 == old.host ? new.host : $0 }) where !order.contains(h) { order.append(h) }
        var hide = hidden.filter { $0 != new.host }
        if old.host != new.host, !hide.contains(old.host) { hide.append(old.host) }
        return (pins, order, hide)
    }

    /// A card's Remove: unpinned and hidden, so neither the pin nor its visits bring it back (Show Removed Sites does).
    public static func remove(_ site: FrequentSites.Site, pinned: [FrequentSites.Site], hidden: [String])
        -> (pinned: [FrequentSites.Site], hidden: [String]) {
        (pinned.filter { $0.host != site.host }, hidden.contains(site.host) ? hidden : hidden + [site.host])
    }

    /// Move Left (-1) and Move Right (+1): the row's hosts with `host` a place over; nil at the row's end.
    public static func move(_ host: String, by step: Int, in row: [String]) -> [String]? {
        guard let i = row.firstIndex(of: host), row.indices.contains(i + step) else { return nil }
        return moving(row, from: i, to: i + step)
    }

    /// The row with the card at `from` moved to `to` (both clamped into the row).
    public static func moving<T>(_ row: [T], from: Int, to: Int) -> [T] {
        guard row.indices.contains(from) else { return row }
        var r = row
        let item = r.remove(at: from)
        r.insert(item, at: min(max(0, to), r.count))
        return r
    }

    /// Where a card dragged with its middle at `x` lands: the slot (of `slots`, the row's frames left to right) whose
    /// middle is nearest.
    public static func dropIndex(x: CGFloat, slots: [CGRect]) -> Int {
        guard !slots.isEmpty else { return 0 }
        return slots.indices.min { abs(slots[$0].midX - x) < abs(slots[$1].midX - x) } ?? 0
    }
}

