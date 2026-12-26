import CoreGraphics

/// What the import's window shows of the picked browser: the first of its spaces, their tabs, and how many extensions.
public struct ImportScene: Equatable, Sendable {
    public struct Tab: Equatable, Sendable {
        /// The space it is in; nil for one of the favorites at the top.
        public let space: Int?
        /// Picked: it goes into the sidebar. Any other goes with the old browser.
        public let comes: Bool
        public init(space: Int?, comes: Bool) { (self.space, self.comes) = (space, comes) }
    }
    /// The favorites first, then a space's after the other's: the order they come over in.
    public var tabs: [Tab] = []
    /// The window's colour in each space.
    public var grounds: [RGB] = []
    public var extensions = 0
    public init() {}

    /// What there is room for in the small window.
    public static let favorites = 4, spaces = 4, icons = 4
    public static func tabs(spaces: Int) -> Int { spaces > 3 ? 3 : 4 }

    /// The window's colour in a space of that theme colour, light as the stage is: a deep one keeps its hue, a grey, black or
    /// missing one gets a pale colour of its own, by where the space stands.
    public static func ground(_ color: RGB?, at i: Int) -> RGB {
        let pale = [RGB(hex: 0xD9E8FE), RGB(hex: 0xFEDDD3), RGB(hex: 0xFCEDB9), RGB(hex: 0xE6E0FA)][i % 4]
        guard let c = color else { return pale }
        let most = max(c.r, c.g, c.b), least = min(c.r, c.g, c.b)
        // Pale already: as it is.
        if least > 0.8 { return c }
        guard most - least > 0.15 else { return pale }
        return RGB.white.mixed(with: RGB(c.r / most, c.g / most, c.b / most), 0.22)
    }

    var pins: Int { tabs.filter { $0.space == nil }.count }
    var coming: [Int] { tabs.indices.filter { tabs[$0].comes } }
    /// The spaces something of comes over, in their order.
    var visited: [Int] { grounds.indices.filter { space in tabs.contains { $0.space == space && $0.comes } } }
}

/// What the import's window is doing.
public enum ImportAct: Equatable, Sendable {
    /// Coming up as the old browser, and waiting.
    case opening
    /// Its tabs go into the sidebar.
    case sidebar
    /// macOS asks, or the passwords are read.
    case unlocking
    case passwords, extensions
    /// All of it is in; or it stopped on the way.
    case over, stopped
}

extension ImportRun {
    public var act: ImportAct {
        if isOver { return failed == nil && !wasStopped ? .over : .stopped }
        guard let step = steps.first(where: { $0.state == .working || $0.state == .unlocking }) else { return .opening }
        switch step.part {
        case .passwords: return step.state == .unlocking ? .unlocking : .passwords
        case .extensions: return .extensions
        default: return step.state == .unlocking ? .opening : .sidebar
        }
    }
}

/// Import from Another Browser…: 1280 × 800 pt, with the old browser's window on it, which turns into Pesto while it is
/// imported. It moves as the welcome does (SetupMotion).
public struct ImportStage: Sendable {
    public static let width = 1280.0, height = 800.0

    public struct Facts: Equatable, Sendable {
        public var browsers = 0
        /// The picked one, and its window's colour.
        public var browser: Int?
        public var frame = RGB(1, 1, 1)
        public var scene = ImportScene()
        /// nil while nothing is imported.
        public var act: ImportAct?
        public init() {}
    }

    /// How big it is in a browser window of that size: never bigger than it is, but where the small window's foot would show.
    public static func scale(in window: CGSize) -> Double {
        let fits = min(window.width / width, window.height / height)
        return max(0.01, min(fits, max(1, window.height / 1400)))
    }

    public private(set) var page = ImportPage.pick
    public private(set) var motion = SetupMotion()
    public private(set) var isBack = false
    public let isStill: Bool
    public var facts = Facts() {
        didSet {
            guard facts != oldValue else { return }
            if facts.act != oldValue.act { play(facts.act) }
            pose()
        }
    }
    /// The browser the pointer or the keys are on.
    public var hover = SetupStage.Hover.none { didSet { if hover != oldValue { pose() } } }

    // What has happened to the window.
    public private(set) var isPesto = false, isTyped = false
    /// How many of the tabs that come are in the sidebar, the space it shows, how many dots of the password and how many
    /// extensions there are.
    public private(set) var taken = 0, dots = 0, extensions = 0
    public private(set) var space: Int?
    private var isNamed = false

    private enum Cue: Equatable, Sendable { case name, pesto, take(Int), space(Int), type, dots(Int), extensions(Int) }
    private var cues: [(due: Double, cue: Cue)] = []
    private var clock = 0.0, turned = -1.0
    /// The most there were: what a browser has more than the next one goes.
    private var most = (tabs: 0, spaces: 0)

    public init(still: Bool) {
        isStill = still
        motion.put(poses, snap: true)
    }

    /// A press this soon after the page changed was meant for the one before.
    public var isTurning: Bool { turned >= 0 && clock - turned < 0.35 }

    public mutating func go(to new: ImportPage) {
        guard new != page else { return }
        hover = .none
        isBack = new.rawValue < page.rawValue
        page = new
        turned = clock
        pose()
    }

    // MARK: What happens, and when

    /// Seconds until the old window stands there.
    public static let rising = 1.5
    public static let dotCount = 9

    /// When each thing happens in an act, in seconds from its start. `isPesto`: the window has its sidebar already.
    private static func script(_ act: ImportAct, _ scene: ImportScene, isPesto: Bool) -> (cues: [(at: Double, cue: Cue)], end: Double) {
        var cues: [(at: Double, cue: Cue)] = [], t = 0.0
        func at(_ wait: Double, _ cue: Cue) {
            t += wait
            cues.append((t, cue))
        }
        if !isPesto, [.sidebar, .passwords, .extensions].contains(act) {
            at(0, .pesto)
            t += act == .sidebar ? 0 : 0.5
        }
        switch act {
        case .sidebar:
            var n = 0
            t += 0.42
            for i in scene.coming where scene.tabs[i].space == nil {
                n += 1
                at(n == 1 ? 0 : 0.105, .take(n))
            }
            for (k, space) in scene.visited.enumerated() {
                at(k == 0 ? 0.33 : 0.9, .space(space))
                t += k == 0 ? 0.12 : 0.36
                for (j, _) in scene.coming.filter({ scene.tabs[$0].space == space }).enumerated() {
                    n += 1
                    at(j == 0 ? 0 : 0.15, .take(n))
                }
            }
            if let first = scene.visited.first, scene.visited.count > 1 { at(0.95, .space(first)) }
            t += 0.6
        case .passwords:
            at(0.45, .type)
            for i in 1...dotCount { at(i == 1 ? 0.3 : 0.08, .dots(i)) }
            t += 0.5
        case .extensions:
            for i in 0..<scene.extensions { at(i == 0 ? 0.42 : 0.17, .extensions(i + 1)) }
            t += 0.6
        case .opening, .unlocking, .over, .stopped: break
        }
        return (cues, t)
    }

    /// How long `act` takes to be seen: the import waits for it before it goes on.
    public static func seconds(_ act: ImportAct, _ scene: ImportScene, isPesto: Bool) -> Double { script(act, scene, isPesto: isPesto).end }

    private mutating func play(_ act: ImportAct?) {
        // What is left of the act before is done at once: the springs take it from there.
        let left = cues
        cues = []
        guard let act else {
            (isPesto, isTyped, isNamed, taken, dots, extensions, space) = (false, false, false, 0, 0, 0, nil)
            return
        }
        left.map(\.cue).forEach { does($0) }
        if act == .opening, !isNamed { cues = [(clock + 0.62, .name)] } else if act != .opening { isNamed = true }
        cues += Self.script(act, facts.scene, isPesto: isPesto).cues.map { (clock + $0.at, $0.cue) }
    }
    private mutating func does(_ cue: Cue) {
        switch cue {
        case .name: isNamed = true
        case .pesto: isPesto = true
        case .take(let n): taken = n
        case .space(let i): space = i
        case .type: isTyped = true
        case .dots(let n): dots = n
        case .extensions(let n): extensions = n
        }
    }

    // MARK: Words and controls

    /// Seconds the new words wait: for the old ones to go, and for the window to pass.
    private var pause: Double { page == .running ? 0.6 : page == .bring && isBack ? 0.34 : 0.2 }

    /// `soon`: on the same page, in the place of others.
    public mutating func show(_ name: String, parts: [(index: Int, delay: Double)], soon: Bool) {
        motion.show(name, parts: parts, from: isBack && !soon ? -10 : 10, first: turned < 0 ? 0 : soon ? 0.15 : pause)
    }
    public mutating func hide(_ name: String, parts: Int) { motion.hide(name, parts: parts, to: isBack ? 6 : -6) }
    public func isGone(_ name: String, parts: Int) -> Bool { motion.isGone(name, parts: parts) }
    public mutating func forget(_ name: String, parts: Int) { motion.forget(name, parts: parts) }

    /// `dt` seconds on; false when nothing moves and nothing is about to.
    @discardableResult
    public mutating func step(_ dt: Double) -> Bool {
        let dt = min(max(dt, 0), 0.05)
        clock += dt
        let due = cues.filter { $0.due <= clock }
        if !due.isEmpty {
            cues.removeAll { $0.due <= clock }
            due.forEach { does($0.cue) }
            pose()
        }
        return motion.step(dt, still: isStill) || !cues.isEmpty
    }

    // MARK: Where everything stands

    private mutating func pose() {
        motion.put(poses)
        for i in facts.scene.tabs.count..<max(facts.scene.tabs.count, most.tabs) { motion.put([.tab(i): .off(to: [:])]) }
        for i in facts.scene.grounds.count..<max(facts.scene.grounds.count, most.spaces) { motion.put([.heading(i): .off(to: [:]), .mark(i): .off(to: [:])]) }
        most = (max(most.tabs, facts.scene.tabs.count), max(most.spaces, facts.scene.grounds.count))
    }

    /// How much a space's row shows of its fade: one space is gone before the next one comes.
    public static func clear(_ alpha: Double) -> Double { max(0, alpha * 2 - 1) }

    /// The small window's own size, and where its sidebar's rows begin.
    public static let window = CGSize(width: 1040, height: 650)
    private var head: Double { facts.scene.pins > 0 ? 113 : 52 }

    private var poses: [SetupActor: SetupPose] {
        var all: [SetupActor: SetupPose] = [:]
        for i in 0..<facts.browsers { all[.browser(i)] = browser(i) }
        let old = window, coming = facts.scene.coming, inside = Set(coming.prefix(taken))
        all[.window] = old
        // Tabs still in the old browser's strip. The ones that stay behind go as Pesto comes.
        let strip = facts.scene.tabs.indices.filter { !inside.contains($0) && (facts.scene.tabs[$0].comes || !isPesto) }
        let hasStrip = !strip.isEmpty || !isPesto
        all[.sheet] = Self.at([.x: isPesto ? 256 : 0, .y: hasStrip ? 44 : 6, .width: isPesto ? 778 : 1040, .height: hasStrip ? (isPesto ? 600 : 606) : 638,
                               .radius: isPesto ? 11 : 0], response: 0.75)
        let left = isPesto ? 264.0 : 86, pins = strip.filter { facts.scene.tabs[$0].space == nil }.count
        let wide = min(124, (1040 - left - 48 - Double(pins) * 44) / Double(max(1, strip.count - pins)))
        var x = left, seen: [Int?: Int] = [:]
        for (i, tab) in facts.scene.tabs.enumerated() {
            // Its place among those of its space that come.
            let row = seen[tab.space, default: 0]
            if tab.comes { seen[tab.space] = row + 1 }
            if inside.contains(i) { all[.tab(i)] = taken(tab, row: row) } else if strip.contains(i) {
                let width = tab.space == nil ? 40 : wide - 4
                var p = Self.at([.x: x, .y: 7, .width: width, .height: 31, .pill: 0, .paper: !isPesto && i == strip.first { facts.scene.tabs[$0].space != nil } ? 1 : 0], response: 0.5)
                p.fade = 0.3
                all[.tab(i)] = p
                x += tab.space == nil ? 44 : wide
            } else { all[.tab(i)] = .off(to: [:], fade: 0.3) }
        }
        all[.plus] = hasStrip && !isPesto ? Self.at([.x: x + 4], response: 0.5) : .off(to: [:], fade: 0.3)
        for i in facts.scene.grounds.indices {
            let here = isPesto && space == i, away = Self.side(i, of: space)
            all[.heading(i)] = here ? Self.at([.x: 0, .y: head], from: [.x: away], response: 0.46, fade: 0.34) : .off(to: [.x: away], response: 0.46, fade: 0.34)
            let shows = isPesto && space != nil && facts.scene.visited.contains(i)
            all[.mark(i)] = shows ? Self.at([.label: here ? 1 : 0.36], response: 0.4, fade: 0.4) : .off(to: [:], fade: 0.3)
        }
        // The old browser's logo under its window, and Pesto's once it is that.
        let runs = page == .running, isOver = facts.act == .over
        all[.badge] = runs && isNamed && !isOver ? Self.at([.x: 640, .y: 566, .scale: 0.7], from: [.scale: 0.56], response: 0.6, fade: 0.6)
            : .off(to: [.scale: isOver ? 0.82 : 0.56], response: 0.6, fade: isOver ? 0.5 : 0.2)
        all[.logo] = runs && isOver ? Self.at([.x: 640, .y: 566, .scale: 0.82], from: [.scale: 0.7], response: 0.7, fade: 0.7) : .off(to: [:], fade: 0.2)
        return all
    }

    private static func at(_ values: [SetupValue: Double], from: [SetupValue: Double] = [:], response: Double, fade: Double = 0.26) -> SetupPose {
        var p = SetupPose(values)
        (p.from, p.response, p.fade) = (from, response, fade)
        return p
    }
    /// Where a space's rows are while another is shown.
    private static func side(_ i: Int, of space: Int?) -> Double { i < space ?? 0 ? -80 : 84 }

    private func taken(_ tab: ImportScene.Tab, row: Int) -> SetupPose {
        guard let of = tab.space else {
            var p = Self.at([.x: 8 + Double(row) * 61, .y: 52, .width: 55, .height: 46, .pill: 1, .paper: 0], response: 0.55, fade: 0.32)
            p.responses = [.x: 0.46, .y: 0.66]
            return p
        }
        let away = Self.side(of, of: space)
        guard of == space else { return .off(to: [.x: away], response: 0.46, fade: 0.32) }
        var p = Self.at([.x: 8, .y: head + 39 + Double(row) * 40, .width: 240, .height: 36, .pill: row == 0 ? 1 : 0, .paper: 0], from: [.x: away], response: 0.55, fade: 0.32)
        p.responses = [.x: 0.46, .y: 0.66]
        return p
    }

    private var window: SetupPose {
        let ground = !isPesto ? facts.frame : space.map { facts.scene.grounds[$0] } ?? RGB(hex: 0xEDF0F4)
        let runs = page == .running, works = isPesto && facts.act != .over && facts.act != .stopped
        // It comes a little nearer while its tabs land, then goes over to where the passwords and extensions are.
        let x = !works ? 640 : facts.act == .sidebar ? 676 : 612.0
        var p = SetupPose([.x: runs ? x : 640, .y: page == .pick ? 1130 : runs ? 306 : 838, .scale: runs ? (works ? 0.875 : 0.82) : 0.86,
                           .red: ground.r * 255, .green: ground.g * 255, .blue: ground.b * 255, .old: isPesto ? 0 : 1, .sidebar: isPesto ? 1 : 0])
        guard page != .pick else { return .off(to: [.y: 1130], response: 0.75, fade: 0.3) }
        p.from = [.y: 1130]
        (p.response, p.fade) = (runs ? 1.5 : 0.75, 0.3)
        p.responses = [.red: 0.9, .green: 0.9, .blue: 0.9, .old: 0.6, .sidebar: 0.6]
        if runs, !isPesto { p.responses[.y] = 0.95 }
        return p
    }

    private func browser(_ i: Int) -> SetupPose {
        switch page {
        case .pick:
            let place = SetupBrowsers(count: facts.browsers).places[i], lit = hover == .over(i), down = hover == .down(i)
            var p = Self.at([.x: place.x, .y: place.y - (lit ? 4 : 0), .scale: place.scale * (lit ? 1.06 : down ? 0.97 : 1)], from: [.scale: place.scale * 0.94],
                            response: hover == .none ? 0.6 : 0.3, fade: 0.36)
            p.first = turned < 0 ? 0 : 0.1
            return p
        case .bring where facts.browser == i: return Self.at([.x: 640, .y: 92, .scale: 0.92], response: 0.6, fade: 0.4)
        default: return .off(to: [:], response: 0.3, fade: 0.2)
        }
    }
}
