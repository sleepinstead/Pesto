import Foundation

/// A choice in Settings shown as a small picture of what it does, as Dia's Tab layout is. The window draws each one.
public enum SettingsPicture: String, CaseIterable, Sendable {
    case themeAutomatic, themeLight, themeDark
    case newTabHome, newTabCommandBar, newTabWebPage
    case tabsAtTop, tabsAtBottom
    case addressInToolbar, addressInSidebar
    case addressLeft, addressCentered
    case toolbarCompact, toolbarRegular, toolbarTall
    case sidebarLeft, sidebarRight
    case panesInARow, panesInAGrid
    case playerSimple, playerArtwork
}

/// Where a row's words stand beside its control. Beside pictures with names under them they are level with the pictures: in the
/// middle of the row they stood 10 pt lower, as if they belonged to the names (bug-2298).
public enum SettingsRowLayout {
    /// The picture with its ring, and with its name under it.
    public static let pictureBox: CGFloat = 54, pictureCell: CGFloat = 74
    private static let margin: CGFloat = 7

    public static func middle(row: CGFloat, words: CGFloat, pictures: Bool) -> CGFloat {
        guard pictures else { return row / 2 }
        // Words taller than a picture keep clear of the row's top.
        return min(max((row - pictureCell) / 2 + pictureBox / 2, margin + words / 2), max(row / 2, row - margin - words / 2))
    }
}
