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
