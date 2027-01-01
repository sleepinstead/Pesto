/// What a click on the sidebar's New Tab row does.
public enum NewTabClick: Equatable, Sendable {
    /// The command bar, or the new tab page.
    case open
    /// ⌘: the clipboard's address or words, in a new tab.
    case paste
    /// ⌥, Dia's: a new pane beside the open tab.
    case split

    public static func of(command: Bool, option: Bool, canPaste: Bool, canSplit: Bool) -> NewTabClick {
        if command, !option, canPaste { return .paste }
        if option, !command, canSplit { return .split }
        return .open
    }
}
