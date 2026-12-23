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

/// The tile before every row of Settings, after Dia's Advanced: a white SF Symbol on a colour. The rows of a card share one
/// colour, so a page reads as its cards and not as confetti.
public enum SettingsIcons {
    public static func tile(_ title: String, on page: SettingsPage) -> SettingsRow.Tile? {
        for (color, symbols) in all[page] ?? [] {
            if let symbol = symbols[title] { return .init(symbol, color) }
        }
        return nil
    }

    /// Every row named here, for the test that each is one.
    static var named: [(SettingsPage, String)] { all.flatMap { page, cards in cards.flatMap(\.1.keys).map { (page, $0) } } }

    private typealias Card = (SettingsRow.Tile.Color, [String: String])

    private static let all: [SettingsPage: [Card]] = [
        .general: [
            (.blue, ["Default browser": "globe", "Open at login": "power", "Import from another browser": "square.and.arrow.down.fill"]),
            (.purple, ["Theme": "circle.lefthalf.filled", "Darken light websites": "moon.fill", "Sites kept light": "sun.max.fill",
                       "Page edges": "rectangle.inset.filled", "Rounded corners": "app"]),
            (.green, ["Restore windows from last time": "arrow.counterclockwise", "Start on a new tab": "flag.fill"]),
            (.orange, ["New tab opens": "plus", "Web page": "link", "Search engine": "magnifyingglass",
                       "Search suggestions": "text.magnifyingglass", "Command Bar": "command"]),
            (.gray, ["Software update": "arrow.down", "Check for updates automatically": "arrow.triangle.2.circlepath",
                     "Get beta versions": "hammer.fill"]),
        ],
        .commandBar: [
            (.orange, ["Recent tabs": "clock.fill", "Results": "list.bullet", "Only this space’s tabs": "square.stack.fill"]),
            (.yellow, ["Quick Actions": "bolt.fill"]),
        ],
        .tabs: [
            (.blue, ["Add new tabs": "plus", "New Tab button above tabs": "arrow.up.to.line", "Switch to new tabs right away": "arrow.right",
                     "Background tabs below the current tab": "arrow.turn.down.right"]),
            (.green, ["⌘-clicking links creates a group": "command", "⌥⇧-click opens links in the group": "option",
                      "Links from pinned folders stay in them": "folder.fill"]),
            (.purple, ["Picture in Picture when you leave a video": "pip.fill", "Also when you switch spaces": "arrow.left.arrow.right",
                       "Full-screen videos in their own Space": "arrow.up.left.and.arrow.down.right"]),
            (.gray, ["Closing and Switching": "xmark", "Pinned Tabs": "pin.fill", "Hover Previews": "eye.fill", "Links and Apps": "link",
                     "Peek": "rectangle.center.inset.filled", "Split View": "rectangle.split.2x1.fill", "Little Window": "macwindow",
                     "Containers": "shippingbox.fill"]),
        ],
        .tabSwitching: [
            (.red, ["Follow the sidebar’s order": "list.bullet", "Go to the tab": "arrow.up.arrow.down",
                    "Reopen tabs from this space only": "square.stack.fill", "Reopen tabs in the background": "arrow.uturn.backward",
                    "Tell me when tabs are archived": "archivebox.fill"]),
            (.blue, ["⌃Tab stays in the current space": "control", "Ring tabs that come from another space": "circle",
                     "Switch tabs from behind other apps": "macwindow.on.rectangle"]),
        ],
        .pinnedTabs: [
            (.orange, ["Load when Pesto opens": "arrow.down.circle.fill", "Start on their pinned page": "pin.fill",
                       "Renamed tabs show the page you’re on": "character.cursor.ibeam"]),
        ],
        .previews: [
            (.teal, ["Folders": "folder.fill", "GitHub pull requests": "arrow.triangle.pull", "Google Calendar": "calendar", "Gmail": "envelope.fill",
                     "Outlook Calendar": "calendar", "Outlook Mail": "envelope.fill", "Notion Calendar": "calendar",
                     "Recent pages in Linear, Notion and Figma": "clock.fill"]),
        ],
        .links: [
            (.blue, ["Open in a Little Window": "macwindow", "Link rules": "arrow.triangle.branch"]),
            (.indigo, ["Installed sites": "square.grid.2x2.fill", "Links to other sites": "arrow.up.right",
                       "Websites that open links": "envelope.fill"]),
        ],
        .peek: [
            (.blue, ["⇧-clicking a link": "shift.fill", "Links to other sites from pinned tabs": "pin.fill",
                     "Links to other sites from every tab": "square.stack.fill"]),
            (.purple, ["Swiping back closes it": "arrow.left", "⌘-clicking Expand opens in the same tab": "arrow.up.left.and.arrow.down.right",
                       "Hide its toolbar until you need it": "eye.slash.fill"]),
        ],
        .splitView: [
            (.blue, ["Four panes": "square.grid.2x2.fill", "Stack panes": "rectangle.split.1x2.fill", "More than four panes": "plus",
                     "Middle-clicking a link adds a pane": "computermouse.fill"]),
        ],
        .littleWindow: [
            (.blue, ["Open from any app with its shortcut": "keyboard.fill", "⌥⌘-clicking a link": "command", "Archive after": "archivebox.fill",
                     "Hide its toolbar until you need it": "eye.slash.fill"]),
        ],
        .containers: [(.indigo, ["Use tab containers": "shippingbox.fill"])],
        .toolbar: [
            (.blue, ["Show in": "link", "Align": "text.alignleft", "Show the page’s title": "textformat", "Show the full address": "globe",
                     "Suggestions under the address": "text.magnifyingglass", "Edit the address in place": "character.cursor.ibeam"]),
            (.purple, ["Height": "arrow.up.and.down", "Icon size": "textformat.size", "Use the website’s color": "paintbrush.fill",
                       "Line under the toolbar": "minus", "Hide until you need it": "eye.slash.fill", "Slide in without waiting": "hare.fill"]),
            (.green, ["Downloads button": "arrow.down", "Downloads in the sidebar": "sidebar.left", "“Add” beside the plus": "plus"]),
            (.red, ["Start over": "arrow.counterclockwise"]),
        ],
        .sidebar: [
            (.blue, ["Position": "sidebar.left", "Space name": "textformat", "Follow the page’s color": "paintbrush.fill", "Translucent": "drop.fill",
                     "Show at once when hidden": "hare.fill", "Outline when it floats": "square"]),
            (.purple, ["Tab height": "arrow.up.and.down", "Text size": "textformat.size", "Corners": "app", "Glow on the open tab": "sparkle",
                       "Tab card on hover": "text.bubble.fill", "Fade tabs that aren’t loaded": "moon.zzz.fill"]),
            (.yellow, ["Per row": "square.grid.3x3.fill", "Stretch the last row": "arrow.left.and.right", "Outline in the site’s colors": "star.fill",
                       "Share across spaces": "person.2.fill", "Fit more in a narrow sidebar": "arrow.right.and.line.vertical.and.arrow.left"]),
            (.green, ["Swipe to switch spaces": "hand.draw.fill", "Haptic feedback when switching": "hand.tap.fill"]),
            (.gray, ["Folders": "folder.fill", "Media Player": "music.note", "Liquid Glass": "drop.fill"]),
        ],
        .folders: [
            (.blue, ["Open folders on cards": "rectangle.fill", "Site icons on folders": "photo.fill", "Loaded tabs stay in sight": "eye.fill",
                     "New folders at the top": "arrow.up.to.line", "Emoji and more icons": "face.smiling.inverse"]),
        ],
        .player: [
            (.red, ["Style": "music.note.list", "Show in the sidebar": "sidebar.left", "Use the space’s color": "paintbrush.fill"]),
        ],
        .glass: [
            (.teal, ["Sidebar controls": "drop.fill", "Only on active items": "circle.inset.filled", "Without color": "circle.lefthalf.filled",
                     "Opacity": "circle.dotted"]),
        ],
        .privacy: [(.gray, ["Block Lists": "list.bullet"])],
        .extensions: [
            (.gray, ["Attach popups to their icon": "text.bubble.fill", "Side panel’s name above its page": "sidebar.right"]),
        ],
        .advanced: [
            (.green, ["Memory and Power": "bolt.fill"]),
            (.indigo, ["Data and Sync": "arrow.triangle.2.circlepath"]),
            (.red, ["Performance": "gauge.with.needle.fill"]),
            (.blue, ["Extensions and DevTools": "hammer.fill", "Chromium’s own settings": "gearshape.fill"]),
            (.gray, ["Version": "info", "Diagnostics": "stethoscope"]),
        ],
        .memory: [
            (.green, ["Free memory from unused tabs": "memorychip.fill", "After": "clock.fill", "Free memory when the Mac runs short": "gauge.with.needle.fill",
                      "Sites that stay active": "sun.max.fill"]),
            (.yellow, ["Power saving": "bolt.fill"]),
        ],
    ]
}
