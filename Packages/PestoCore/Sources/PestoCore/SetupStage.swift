import Foundation

/// The welcome's stage: 1280 × 800 pt, a page on it at a time. It knows where everything stands on each page and keeps the time
/// of what happens on its own, on the clock it is stepped with.
public struct SetupStage: Sendable {
    public static let width = 1280.0, height = 800.0

    /// What the stage shows besides its page.
    public struct Facts: Equatable, Sendable {
        public var browsers = 0
        /// The picked one.
        public var browser: Int?
        /// 0 to 1, nil when no import is under way.
        public var progress: Double?
        public var failed = false
        /// Favorites in the small window's sidebar.
        public var favorites = 4
        public var color = SpaceColor.graphite
        public var addressInSidebar = false
        /// The bottom's buttons.
        public var hasMain = false, hasSecond = false
        public var dot: Int?
        public init() {}
    }
    public enum Hover: Equatable, Sendable { case none, over(Int), down(Int) }

    public private(set) var page: ImportPage
    public private(set) var motion = SetupMotion()
    /// Back was pressed: the page comes from where the other one went.
    public private(set) var isBack = false
    public var facts = Facts() {
        didSet {
            guard facts != oldValue else { return }
            // An import starts, or starts again.
            if oldValue.progress == nil { carried = -0.6 * Self.carryingSpeed }
            pose()
        }
    }
    public var hover = Hover.none { didSet { if hover != oldValue { pose() } } }
    /// The pointer rests on the small window: its sidebar stays.
    public var isNear = false { didSet { if isNear != oldValue, page == .alone { folds(!isNear) } } }
    public var pointer = (x: 0.0, y: 0.0) { didSet { if page == .spaces || page == .privacy || page == .ready { pose() } } }
    /// The first page's film: nothing, the logo, the logo over the window, and the words.
    public private(set) var film = 3
    /// The sites are in their spaces, or the sidebar is folded.
    public private(set) var isArranged = false
    public let isStill: Bool

    private enum Cue: Sendable { case film(Int), arrange, fold }
    private var cues: [(due: Double, cue: Cue)] = []
    private var clock = 0.0
    private var turned = -1.0
    /// How far the tiles are with the import: one that is over at once still takes them across, one after the other.
    private var carried = 0.0
    /// The seconds that takes, from the import's start.
    public static let carrying = 0.6 + 1 / carryingSpeed
    private static let carryingSpeed = 0.75

    /// `plays` starts with the film; without it the page stands there.
    public init(page: ImportPage, plays: Bool, still: Bool) {
        self.page = page
        isStill = still
        isArranged = page == .spaces || page == .alone
        if plays, page == .welcome, !still {
            film = 0
            cues = [(0.25, .film(1)), (1.05, .film(2)), (1.45, .film(3))]
        }
        motion.put(poses, snap: true)
    }

    /// How long the old page has to leave before the new one comes.
    public static let leaving = 0.15
    /// A press this soon after the page changed was meant for the one before.
    public var isTurning: Bool { clock - turned < Self.leaving && turned >= 0 }

    // MARK: From page to page

    public mutating func go(to new: ImportPage) {
        guard new != page else { return }
        hover = .none
        pointer = (0, 0)
        isBack = new.rawValue < page.rawValue
        page = new
        film = 3
        turned = clock
        isNear = false
        cues = []
        isArranged = false
        switch new {
        case .spaces: if isBack || isStill { isArranged = true } else { cues = [(clock + 0.76, .arrange)] }
        case .alone: cues = [(clock + 1, .fold)]
        default: break
        }
        pose()
    }

    /// To the end of the film.
    public mutating func skipFilm() {
        guard film < 3 else { return }
        cues = []
        film = 3
        pose()
    }

    private mutating func folds(_ folded: Bool) {
        cues = []
        isArranged = folded
        pose()
    }

    private mutating func pose() { motion.put(poses) }

    /// Words and controls of a page come and go with it. `delay` is on top of the old page's leaving.
    public mutating func show(_ page: String, parts: [(index: Int, delay: Double)], from: Double = 14) {
        motion.show(page, parts: parts, from: isBack ? -from : from, first: turned < 0 ? 0 : Self.leaving)
    }
    public mutating func hide(_ page: String, parts: Int) { motion.hide(page, parts: parts, to: isBack ? 8 : -8) }
    public func isGone(_ page: String, parts: Int) -> Bool { motion.isGone(page, parts: parts) }
    public mutating func forget(_ page: String, parts: Int) { motion.forget(page, parts: parts) }

    /// `dt` seconds on; false when nothing moves and nothing is about to.
    @discardableResult
    public mutating func step(_ dt: Double) -> Bool {
        // A frame that took long goes on from where it was instead of jumping.
        let dt = min(max(dt, 0), 0.05)
        clock += dt
        for cue in cues where clock >= cue.due {
            switch cue.cue {
            case .film(let n): film = n
            case .arrange, .fold: isArranged = true
            }
            pose()
        }
        cues.removeAll { clock >= $0.due }
        var carries = false
        if page == .running, let progress = facts.progress, carried < progress {
            carried = min(progress, carried + dt * Self.carryingSpeed)
            carries = true
            pose()
        }
        return motion.step(dt, still: isStill) || !cues.isEmpty || carries
    }

    // MARK: Where everything stands

    /// The space each site is in (Work, Projects, Free time), and its place in the ring round the lock.
    static let groups = [0, 0, 2, 1, 1, 2, 1, 0]
    private static let ring: [(x: Double, y: Double)] = [(-1, -1), (-1, 0), (1, -1), (0, 1), (0, -1), (1, 0), (1, 1), (-1, 1)]
    private static let hues: [UInt32] = [0x7DBBFF, 0xFF9B85, 0xFFD465]

    /// `hue` on white, 0 to 255 each.
    private static func tint(_ hue: RGB, _ amount: Double) -> [SetupValue: Double] {
        func part(_ v: Double) -> Double { (255 + (v * 255 - 255) * amount).rounded() }
        return [.red: part(hue.r), .green: part(hue.g), .blue: part(hue.b)]
    }

    private var poses: [SetupActor: SetupPose] {
        var all: [SetupActor: SetupPose] = [:]
        for i in 0..<8 { all[.tile(i)] = tile(i) }
        for i in 0..<facts.browsers { all[.browser(i)] = browser(i) }
        for i in 0..<5 { all[.glow(i)] = glow(i) }
        all[.logo] = logo
        all[.window] = window
        all[.main] = foot(facts.hasMain, x: facts.hasSecond ? 710 : 640)
        all[.second] = foot(facts.hasSecond, x: facts.hasMain ? 538 : 640)
        all[.ground] = ground
        all[.rail] = facts.progress != nil && page == .running ? Self.fading([:], fade: 0.26) : .off(to: [:])
        all[.dots] = facts.dot.map { Self.fading([.x: Double($0)], fade: 0.3) } ?? .off(to: [:])
        all[.pointer] = Self.moving([.x: pointer.x, .y: pointer.y], response: 0.8)
        return all
    }

    private static func fading(_ values: [SetupValue: Double], fade: Double) -> SetupPose {
        var p = SetupPose(values)
        (p.response, p.fade) = (0.33, fade)
        return p
    }
    private static func moving(_ values: [SetupValue: Double], response: Double) -> SetupPose {
        var p = SetupPose(values)
        p.response = response
        return p
    }

    private var ground: SetupPose {
        let colors: [ImportPage: UInt32] = [.welcome: 0xEEF5FF, .spaces: 0xFBFCFF, .alone: 0xFAFBFD]
        let values = page == .ready ? Self.tint(RGB(hex: SetupGlow.colors(facts.color)[0]), 0.3) : Self.tint(RGB(hex: colors[page] ?? 0xFFFFFF), 1)
        return Self.moving(values, response: 0.6)
    }

    private func foot(_ on: Bool, x: Double) -> SetupPose {
        guard on else { return .off(to: [:], fade: 0.15) }
        var p = SetupPose([.x: x])
        (p.response, p.first) = (0.42, 0.12)
        return p
    }

    private func tile(_ i: Int) -> SetupPose {
        let group = Self.groups[i], hue = RGB(hex: Self.hues[group])
        func at(_ x: Double, _ y: Double, _ w: Double, _ h: Double, radius: Double, _ color: [SetupValue: Double], depth: Double, named: Bool = false,
                grown: Double, wait: Double = 0, first: Double, response: Double) -> SetupPose {
            var p = SetupPose(color.merging([.x: x, .y: y, .width: w, .height: h, .radius: radius, .depth: depth, .label: named ? 1 : 0,
                                             .picture: named ? 0.56 : w < 60 ? 0.62 : min(1.1, w / 112)]) { $1 })
            p.from = [.grown: grown]
            (p.wait, p.first, p.response) = (wait, first, response)
            return p
        }
        let soft = Self.tint(hue, [0.32, 0.3, 0.42][group]), cell = Self.ring[i], n = Double(i)
        switch page {
        case .spaces where !isArranged:
            let side = [96.0, 74, 104, 84, 68, 62, 90, 64][i]
            return at([420.0, 296, 846, 700, 592, 984, 800, 470][i], [164.0, 296, 172, 418, 226, 364, 306, 396][i], side, side, radius: 22, soft, depth: 8,
                      grown: 0.6, first: n * 0.035, response: 0.55)
        case .spaces:
            let row = [0, 1, 0, 2, 0, 1, 1, 2][i], rows = group == 2 ? 2.0 : 3
            return at([392.0, 640, 888][group], 290 + (Double(row) - (rows - 1) / 2) * 84, 212, 72, radius: 24, Self.tint(hue, [0.5, 0.36, 0.24][row]), depth: 5,
                      named: true, grown: 0.9, wait: Double(row) * 0.035 + Double(group) * 0.025, first: Double(row + group) * 0.03, response: 0.58)
        case .privacy:
            return at(640 + cell.x * 97, 290 + cell.y * 97, 88, 88, radius: 23, soft, depth: 3, grown: 0.94, wait: n * 0.018, first: 0.15 + n * 0.012, response: 0.6)
        case .running:
            guard facts.progress != nil else {
                let gray = facts.failed && group == 0 ? [SetupValue.red: 223.0, .green: 226, .blue: 231] : soft
                return at(640 + cell.x * 136, 290 + cell.y * 136, 124, 124, radius: 32, gray, depth: 0, grown: 0.8,
                          wait: (cell.x * cell.x + cell.y * cell.y - 1) * 0.045, first: 0.2, response: 0.55)
            }
            return at(carried > (n + 0.4) / 9 ? 802 : 478, 290, 56, 56, radius: 16, soft, depth: 0, grown: 1, first: 0.55, response: 0.7)
        default: return .off()
        }
    }

    private var logo: SetupPose {
        func at(_ x: Double, _ y: Double, _ scale: Double, grown: Double, first: Double = 0, response: Double = 0.5, fade: Double = 0.26) -> SetupPose {
            var p = SetupPose([.x: x, .y: y, .scale: scale])
            p.from = [.grown: grown]
            (p.first, p.response, p.fade) = (first, response, fade)
            return p
        }
        switch page {
        case .welcome where film == 1: return at(640, 290, 188.0 / 104, grown: 0.7, response: 0.62, fade: 0.35)
        case .welcome where film > 1: return at(640, 126, 96.0 / 104, grown: 0.7, response: 0.62, fade: 0.35)
        case .running: return at(facts.progress == nil ? 640 : 802, 290, 1, grown: 0.6, first: 0.12)
        case .ready: return at(640, 276, 1.5, grown: 0.4, first: 0.16)
        default: return .off()
        }
    }

    private func browser(_ i: Int) -> SetupPose {
        func at(_ x: Double, _ y: Double, _ scale: Double, first: Double = 0, response: Double = 0.5) -> SetupPose {
            var p = SetupPose([.x: x, .y: y, .scale: scale])
            p.from = [.grown: 0.8]
            (p.first, p.response) = (first, response)
            return p
        }
        switch page {
        case .pick:
            let place = SetupBrowsers(count: facts.browsers).places[i]
            let lit = hover == .over(i), down = hover == .down(i)
            return at(place.x, place.y - (lit ? 5 : 0), place.scale * (lit ? 99 : down ? 89 : 94) / 104, first: (isBack ? 0.03 : 0.13) + Double(i) * 0.022,
                      response: hover == .none ? 0.42 : 0.26)
        case .bring where facts.browser == i: return at(640, 140, 0.88)
        case .running where facts.browser == i && facts.progress != nil: return at(478, 290, 0.88)
        default: return .off()
        }
    }

    private var window: SetupPose {
        let side = facts.addressInSidebar && page != .alone, rows = (facts.favorites + 3) / 4, top = side ? 90.0 : 52
        func at(_ y: Double, _ scale: Double, from: [SetupValue: Double], first: Double = 0, response: Double = 0.5, fade: Double = 0.3) -> SetupPose {
            var p = SetupPose([.x: 640, .y: y, .scale: scale, .radius: 16, .folded: page == .alone && isArranged ? 1 : 0, .side: side ? 1 : 0,
                               .favorites: top, .tabs: top + Double(rows) * 54 + (rows > 0 ? 6 : 0)])
            p.from = from
            (p.first, p.response, p.fade) = (first, response, fade)
            return p
        }
        switch page {
        case .welcome where film > 1: return at(754, 0.88, from: [.y: 930], response: 0.62)
        case .alone: return at(290, 0.66, from: [.y: isBack ? 274 : 308], first: 0.17)
        case .color, .address: return at(402, 0.62, from: [.y: isBack ? 386 : 420], first: 0.17)
        case .ready: return .off(to: [.y: 276, .scale: 0.15], response: 0.45, fade: 0.4)
        case .spaces where !isBack: return .off(to: [.y: 860], fade: 0.3)
        case .privacy: return .off(to: [.y: 300], response: 0.4)
        case .pick: return .off(to: [.y: 280], response: 0.4)
        default: return .off(to: [:], response: 0.4)
        }
    }

    private func glow(_ i: Int) -> SetupPose {
        let away = SetupGlow.away[i]
        guard page == .ready else { return .off(to: [:], fade: 0.3) }
        var p = SetupPose([.x: 0, .y: 0, .scale: 1])
        p.from = [.x: away.x, .y: away.y, .scale: 0.2]
        (p.first, p.response, p.fade) = (0.05 + [0, 0.05, 0.1, 0.15, 0][i], 0.86, 0.6)
        return p
    }
}

/// The soft light of the last page, in the picked colour.
public enum SetupGlow {
    /// Its middle, its width, which of the three colours it has (3 is white) and how strong it is.
    public static let spots: [(x: Double, y: Double, width: Double, color: Int, alpha: Double)] = [
        (40, 800, 1420, 0, 0.95), (1260, 780, 1360, 1, 0.95), (1240, -40, 1180, 2, 0.95), (40, -40, 1100, 0, 0.5), (640, 340, 900, 3, 0.95),
    ]
    /// Where each comes from, from its place.
    static let away: [(x: Double, y: Double)] = [(530, -444), (-550, -424), (-490, 246), (520, 236), (0, -54)]
    /// How far the pointer takes each.
    public static let depth = [26.0, 18, 32, 14, 0]
    /// How strong it is from its middle out, in equal steps.
    public static let falloff = [1, 0.95, 0.82, 0.63, 0.42, 0.22, 0.08, 0]

    public static func colors(_ color: SpaceColor) -> [UInt32] {
        switch color {
        case .graphite: return [0xA9B6CE, 0xC6C2DC, 0xD3DCE8]
        case .green: return [0x5FCD9B, 0x93DCE2, 0xD9EA8E]
        case .blue: return [0x55B6F2, 0x93A8FF, 0x93E4F1]
        case .purple: return [0x9189EA, 0xF3A8DA, 0x9FC5FF]
        case .amber: return [0xFFBA4D, 0xFF9F8B, 0xFFE47E]
        case .pink: return [0xF68CA8, 0xFFBA92, 0xD5A9FF]
        case .red: return [0xFF828B, 0xFFB57E, 0xFFA9D1]
        case .orange: return [0xFF9464, 0xFFCA65, 0xFF9FB2]
        }
    }
}

/// Where the browsers stand on "Bring your browser along": up to four in a row, then rows as equal as they can be, each in the
/// middle. More than eight stand closer, so the button under them stays free.
public struct SetupBrowsers: Equatable, Sendable {
    public struct Place: Equatable, Sendable { public let x, y, scale: Double }
    public let places: [Place]
    /// From one to the next.
    public let step: Double

    public init(count: Int) {
        let across = count <= 4 ? max(1, count) : count <= 6 ? 3 : count <= 8 ? 4 : count <= 10 ? 5 : 6, rows = max(1, (count + across - 1) / across)
        let wide = across <= 4 ? 184.0 : 160, high = rows <= 2 ? 176.0 : 138, scale = rows <= 2 ? 1 : 0.75, middle = rows == 1 ? 390.0 : 408
        step = wide
        places = (0..<count).map { i in
            let row = i / across, inRow = min(across, count - row * across)
            return Place(x: 640 + (Double(i % across) - Double(inRow - 1) / 2) * wide, y: middle + (Double(row) - Double(rows - 1) / 2) * high, scale: scale)
        }
    }

    /// The one an arrow key goes to from `i`: left and right through all of them, up and down to the nearest in the next row.
    public func moved(from i: Int, right: Int, down: Int) -> Int {
        guard places.indices.contains(i) else { return 0 }
        if right != 0 { return min(max(0, i + right), places.count - 1) }
        let rows = Set(places.map(\.y)).sorted(), row = rows.firstIndex(of: places[i].y)! + down
        guard rows.indices.contains(row) else { return i }
        return places.indices.filter { places[$0].y == rows[row] }.min { abs(places[$0].x - places[i].x) < abs(places[$1].x - places[i].x) } ?? i
    }
}
