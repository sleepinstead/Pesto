import PestoCore
import Testing

/// Settings ▸ Shortcuts: commands under their menus, a search, a filter, and what the chosen one says.
struct ShortcutListTests {
    static let command = KeyChord.Modifiers.command.rawValue
    static let shift = KeyChord.Modifiers.shift.rawValue

    static func row(_ id: String, _ section: MenuSection, _ keys: [KeyChord] = [], changed: Bool = false) -> ShortcutList.Row {
        .init(id: id, name: id.capitalized, section: section, keys: keys, changed: changed)
    }
    static let rows = [
        row("loose", .none, [KeyChord(key: "j", modifiers: command)]),
        row("tab", .file, [KeyChord(key: "t", modifiers: command)]),
        row("reopen", .file, [KeyChord(key: "t", modifiers: command | shift)], changed: true),
        row("docs", .help),
        row("settings", .app, [KeyChord(key: ",", modifiers: command)]),
        row("mute", .tabs),
    ]

    @Test func commandsStandUnderTheirMenusInTheMenuBarsOrder() {
        let groups = ShortcutList.groups(Self.rows)
        #expect(groups.map(\.title) == ["Pesto", "File", "Tabs", "More"])
        #expect(groups[1].rows.map(\.id) == ["tab", "reopen"])
        #expect(!groups.flatMap(\.rows).contains { $0.id == "docs" })
    }

    @Test func aSearchTakesNamesAndKeys() {
        #expect(ShortcutList.groups(Self.rows, query: "mut").map(\.title) == ["Tabs"])
        #expect(ShortcutList.groups(Self.rows, query: "command shift t").flatMap(\.rows).map(\.id) == ["reopen"])
        #expect(ShortcutList.groups(Self.rows, query: "⇧⌘T").flatMap(\.rows).map(\.id) == ["reopen"])
        #expect(ShortcutList.groups(Self.rows, query: "zzz").isEmpty)
    }

    @Test func theFilterKeepsTheChangedOrTheOnesWithoutKeys() {
        #expect(ShortcutList.groups(Self.rows, filter: .customized).flatMap(\.rows).map(\.id) == ["reopen"])
        #expect(ShortcutList.groups(Self.rows, filter: .withoutKeys).flatMap(\.rows).map(\.id) == ["mute"])
        #expect(ShortcutList.empty(query: " ", filter: .customized) == "You haven’t changed any shortcuts.")
        #expect(ShortcutList.empty(query: "x", filter: .customized) == "No shortcuts found")
        #expect(ShortcutList.Filter.allCases.map(\.title) == ["All Shortcuts", "Customized", "Without Keys"])
    }

    @Test func arrowsGoThroughTheGroupsAndStopAtTheEnds() {
        let groups = ShortcutList.groups(Self.rows)
        #expect(ShortcutList.step(from: "settings", by: 1, in: groups) == "tab")
        #expect(ShortcutList.step(from: "tab", by: -1, in: groups) == "settings")
        #expect(ShortcutList.step(from: "settings", by: -1, in: groups) == "settings")
        #expect(ShortcutList.step(from: "loose", by: 1, in: groups) == "loose")
        #expect(ShortcutList.step(from: "docs", by: 1, in: groups) == "settings")
        #expect(ShortcutList.step(from: nil, by: 1, in: []) == nil)
    }

    @Test func sharedKeysAreNamed() {
        let t = KeyChord(key: "t", modifiers: Self.command)
        let two = [Self.row("a", .file, [t]), Self.row("b", .file, [t]), Self.row("c", .file)]
        #expect(ShortcutList.sharedLine(for: "a", in: two) == "Also used by B.")
        #expect(ShortcutList.sharedLine(for: "c", in: two) == nil)
        #expect(ShortcutList.sharedLine(for: "tab", in: Self.rows) == nil)
        let three = two + [Self.row("d", .view, [t]), Self.row("e", .view, [t])]
        #expect(ShortcutList.sharedLine(for: "a", in: three) == "Also used by B, D and E.")
    }
}
