import Foundation

/// The menu a command is in. Its raw values are only compared, never stored.
public enum MenuSection: String, Codable, CaseIterable, Sendable {
    case app, file, edit, view, tabs, profiles, archive, window, help, none

    /// The menu's name, over its commands in Settings ▸ Shortcuts. The ones in no menu come last, as "More".
    public var title: String {
        switch self {
        case .app: return "Hash"
        case .file: return "File"
        case .edit: return "Edit"
        case .view: return "View"
        case .tabs: return "Tabs"
        case .profiles: return "Profiles"
        case .archive: return "History"
        case .window: return "Window"
        case .help: return "Help"
        case .none: return "More"
        }
    }
}

/// Settings ▸ Shortcuts' list: every command under the menu it is in, Help's left out.
public enum ShortcutList {
    public struct Row: Equatable, Identifiable, Sendable {
        public let id, name: String
        public let section: MenuSection
        public let keys: [KeyChord]
        /// The user gave it other keys, or changed who gets them.
        public let changed: Bool
        public init(id: String, name: String, section: MenuSection, keys: [KeyChord], changed: Bool) {
            self.id = id
            self.name = name
            self.section = section
            self.keys = keys
            self.changed = changed
        }
    }

    public struct Group: Equatable, Sendable {
        public let title: String
        public let rows: [Row]
    }

    public enum Filter: Int, CaseIterable, Sendable {
        case all, customized, withoutKeys
        public var title: String {
            switch self {
            case .all: return "All Shortcuts"
            case .customized: return "Customized"
            case .withoutKeys: return "Without Keys"
            }
        }
        func takes(_ row: Row) -> Bool {
            switch self {
            case .all: return true
            case .customized: return row.changed
            case .withoutKeys: return row.keys.isEmpty
            }
        }
    }

    public static func groups(_ rows: [Row], query: String = "", filter: Filter = .all) -> [Group] {
        MenuSection.allCases.filter { $0 != .help }.compactMap { section in
            let found = rows.filter { $0.section == section && filter.takes($0) && ShortcutSearch.matches(query, name: $0.name, shortcuts: $0.keys) }
            return found.isEmpty ? nil : Group(title: section.title, rows: found)
        }
    }

    /// What an empty list says.
    public static func empty(query: String, filter: Filter) -> String {
        if !query.trimmingCharacters(in: .whitespaces).isEmpty { return "No shortcuts found" }
        return filter == .customized ? "You haven’t changed any shortcuts." : "Every command has a shortcut."
    }

    /// The command ↑ or ↓ goes to: the first when `id` isn't in the list, and no further than its ends.
    public static func step(from id: String?, by: Int, in groups: [Group]) -> String? {
        let ids = groups.flatMap(\.rows).map(\.id)
        guard let now = ids.firstIndex(where: { $0 == id }) else { return ids.first }
        return ids[min(max(0, now + by), ids.count - 1)]
    }

    /// "Also used by New Window.", or nil when no other command has its keys.
    public static func sharedLine(for id: String, in rows: [Row]) -> String? {
        guard let keys = rows.first(where: { $0.id == id })?.keys.first else { return nil }
        let names = rows.filter { $0.id != id && $0.keys.contains(keys) }.map(\.name)
        guard let last = names.last else { return nil }
        return "Also used by " + (names.count == 1 ? last : names.dropLast().joined(separator: ", ") + " and " + last) + "."
    }
}
