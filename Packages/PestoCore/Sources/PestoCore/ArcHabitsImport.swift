import Foundation

/// Arc's switches that the Arc import brings with Settings ticked (bug-1726): Peek, Little Window and Max, the ones
/// on bug-1726's list that Pesto has under the same name and Arc keeps a key for. They used to come over as Pesto's defaults,
/// so after a switch Pesto peeked, previewed or tidied where the person's Arc didn't. Arc's preferences hold a key only
/// once it was set, and a key it never wrote says nothing about what was chosen: only a value Arc stored comes over, as
/// View ▸ Show Toolbar's does, and Pesto's own stays otherwise. The app reads `arcKeys` from Arc's preferences and hands
/// them over, so nothing here reads them.
public enum ArcHabitsImport {
    /// One of Arc's preference keys, holding Pesto's value (`same`) or its opposite.
    public enum ArcKey: Equatable, Sendable {
        case same(String)
        case opposite(String)

        public var name: String {
            switch self {
            case .same(let name), .opposite(let name): return name
            }
        }
    }

    /// One switch: Pesto's setting, by its name in settings.json, and Arc's keys in the order they are read. The first
    /// Arc holds as a Bool gives the value.
    public struct Habit {
        public let name: String
        public let setting: WritableKeyPath<AppSettings, Bool>
        public let arcKeys: [ArcKey]
    }

    /// What Arc stored for one switch, by Pesto's setting name.
    public struct Value: Equatable, Sendable {
        public var name: String
        public var isOn: Bool

        public init(name: String, isOn: Bool) {
            self.name = name
            self.isOn = isOn
        }
    }

    /// The keys are Arc 1.172.2's (the Settings window's Links and Max, and the
    /// against a real Arc preferences file: ten are in it, and `shiftClickModalEntryPointEnabled` is the key the
    /// Shift-click Peek runs used. `disableShiftClickToOpenLinksInModal` is Arc's other Shift-click Peek key, the
    /// opposite way round, read only where `shiftClickModalEntryPointEnabled` was never written (the measured key comes
    /// first). The rest of bug-1726's list has no Arc key and keeps Pesto's default: Peek in every tab (bug-12), Expand in the
    /// after:".
    public static let all: [Habit] = [
        Habit(name: "peekLinksToOtherSites", setting: \.peekLinksToOtherSites, arcKeys: [.same("modalEnabled")]),
        Habit(name: "peekOnShiftClick", setting: \.peekOnShiftClick,
              arcKeys: [.same("shiftClickModalEntryPointEnabled"), .opposite("disableShiftClickToOpenLinksInModal")]),
        Habit(name: "littleWindowShortcutEverywhere", setting: \.littleWindowShortcutEverywhere,
              arcKeys: [.same("globalLittleBrowserHotkeyEnabled")]),
        Habit(name: "littleWindowOnOptionCommandClick", setting: \.littleWindowOnOptionCommandClick,
              arcKeys: [.same("optionCommandClickLittleArcEntryPointEnabled")]),
        // General ▸ Warn before quitting; "Quit, and don't ask again" stores it off (bug-1999).
        Habit(name: "warnBeforeQuitting", setting: \.warnBeforeQuitting, arcKeys: [.same("shouldWarnBeforeQuitting")]),
    ]

    /// Every preference key the switches read, for the app to fetch from Arc's preferences.
    public static var arcKeys: [String] { all.flatMap { $0.arcKeys.map(\.name) } }

    /// Arc's value for one switch, nil when its preferences hold none of its keys as a Bool. A number or a string under
    /// the key is no value of the switch: UserDefaults and NSDictionary hand a stored 1 over as an NSNumber, which
    /// `as? Bool` would take.
    public static func value(_ habit: Habit, in prefs: [String: Any]) -> Bool? {
        for key in habit.arcKeys {
            guard let number = prefs[key.name] as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { continue }
            if case .opposite = key { return !number.boolValue }
            return number.boolValue
        }
        return nil
    }

    /// The switches Arc stored a value for, in `all`'s order, so two reads of one file are equal (an import plan is
    /// compared whole).
    public static func values(in prefs: [String: Any]) -> [Value] {
        all.compactMap { habit in value(habit, in: prefs).map { Value(name: habit.name, isOn: $0) } }
    }

    /// Puts Arc's values (`values(in:)`) into `settings` and says how many changed one, so a second import changes
    /// nothing. A name that is no switch here is left alone.
    @discardableResult
    public static func apply(_ values: [Value], to settings: inout AppSettings) -> Int {
        var changed = 0
        for arc in values {
            guard let habit = all.first(where: { $0.name == arc.name }), settings[keyPath: habit.setting] != arc.isOn else { continue }
            settings[keyPath: habit.setting] = arc.isOn
            changed += 1
        }
        return changed
    }
}
