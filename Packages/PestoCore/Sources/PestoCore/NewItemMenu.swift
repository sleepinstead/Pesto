/// The sidebar's + menu, in Dia's list panel: what it makes, what each row runs, and which can't run now.
public enum NewItemMenu {
    public struct Row: Equatable, Sendable {
        /// The command it runs (KeyBindingRegistry's id), whose shortcut shows at its end.
        public let action: String
        public let title: String
        public let symbol: String
        public let enabled: Bool
    }

    /// The rows, a line between the groups. `folder` is the command's name now (New Group with folders on cards).
    public static func groups(folder: String, cards: Bool, canSplit: Bool, incognito: Bool) -> [[Row]] {
        [
            [Row(action: "newTab", title: "New Tab", symbol: "plus", enabled: true),
             Row(action: "addSplitView", title: "New Split", symbol: "rectangle.split.2x1", enabled: canSplit)],
            [Row(action: "newFolder", title: folder, symbol: cards ? "rectangle.stack" : "folder", enabled: true),
             Row(action: "newNote", title: "New Note", symbol: "note.text", enabled: !incognito)],
            [Row(action: "newSpace", title: "New Space", symbol: "square.on.square", enabled: true)],
        ]
    }

    /// Arc's menu shows the key equivalents of its main menu: ⌃⇧= reads "⌃+".
    public static func shortcut(_ display: String) -> String { display.replacing("⇧=", with: "+") }
}
