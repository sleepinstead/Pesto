import Foundation

/// One line of a Settings box: its name, the help under it, and its control. The control reads and writes
/// `AppSettings` by itself; what needs the app (the Mac's default browser, a sheet) names it for the window to do.
public struct SettingsRow: Identifiable {
    public enum Unit: Sendable { case points, percent, count }

    /// A square of colour with a glyph before the name, as Dia's Advanced has.
    public struct Tile: Hashable, Sendable {
        public enum Color: String, Sendable { case blue, green, red, purple, orange, yellow, gray, indigo, teal }
        public let symbol: String
        public let color: Color
        public init(_ symbol: String, _ color: Color) {
            self.symbol = symbol
            self.color = color
        }
    }

    public struct Check {
        public let title: String
        public let get: (AppSettings) -> Bool
        public let set: (inout AppSettings, Bool) -> Void
    }

    public enum Control {
        case toggle(get: (AppSettings) -> Bool, set: (inout AppSettings, Bool) -> Void)
        case choice(titles: [String], get: (AppSettings) -> Int, set: (inout AppSettings, Int) -> Void)
        /// A menu whose items are each ticked on their own, and what its button reads.
        case checks([Check], label: (AppSettings) -> String)
        case slider(range: ClosedRange<Double>, step: Double, label: (AppSettings) -> String,
                    get: (AppSettings) -> Double, set: (inout AppSettings, Double) -> Void)
        case text(placeholder: String, get: (AppSettings) -> String, set: (inout AppSettings, String) -> Void)
        case button(String, SettingsCommand)
        case page(SettingsPage)
        case app(SettingsAppControl)
    }

    public let title: String
    public let help: String
    public fileprivate(set) var tile: Tile?
    public let control: Control
    /// One for each of a choice's options, when it is made by picking a picture instead of from a menu.
    public let pictures: [SettingsPicture]
    /// Other words a search finds it by.
    public let keywords: String
    /// Shown only then: a row that does nothing while another setting is off isn't there.
    public let shows: (AppSettings) -> Bool
    public let enabled: (AppSettings) -> Bool
    /// The row to light when a search finds this one while it is hidden.
    public let hangsOn: String?

    public var id: String { title }
}

/// What a Settings button does; the window knows how.
public enum SettingsCommand: String, CaseIterable, Sendable {
    case importData, quickActions, lightSites, keepActiveSites, airTraffic, linkHandlers, installedApps
    case clearBrowsingData, chromiumSettings, resetToolbar, copyVersion, essentialShortcuts, exportDiagnostics
}

/// A control whose value isn't in `AppSettings`.
public enum SettingsAppControl: String, CaseIterable, Sendable {
    case defaultBrowser, openAtLogin, searchEngine, shareFavorites, secureDNS, passkeys
    /// The toolbar's right-hand buttons, a row each, dragged into order.
    case toolbarButtons
    /// The version, what the updater is doing, and its button.
    case softwareUpdate
}

public struct SettingsSection: Identifiable {
    /// A block the window draws itself, because it is a list of things and not of settings.
    public enum Hosted: String, CaseIterable, Sendable {
        case profiles, profile, extensions, shortcuts, containers, blockLists, data, performance
        /// It fills the page and scrolls by itself.
        public var fillsPage: Bool { self == .shortcuts }
    }

    public let title: String
    public fileprivate(set) var rows: [SettingsRow]
    /// What the card is about, in small text under its title, for a feature whose name doesn't say it.
    public let about: String
    /// A line of small text under the card.
    public let note: String
    public let hosted: Hosted?
    public var id: String { title + (rows.first?.title ?? hosted?.rawValue ?? "") }

    init(_ title: String = "", about: String = "", note: String = "", rows: [SettingsRow]) {
        self.title = title
        self.about = about
        self.rows = rows
        self.note = note
        hosted = nil
    }

    init(_ hosted: Hosted) {
        title = ""
        about = ""
        rows = []
        note = ""
        self.hosted = hosted
    }
}

/// Every page of Settings as data. The window draws it, search looks through it, and the tests walk it.
public enum SettingsCatalog {
    private typealias Settings = AppSettings
    private static let always: (AppSettings) -> Bool = { _ in true }

    private static func row(_ title: String, _ help: String = "", _ control: SettingsRow.Control, tile: SettingsRow.Tile? = nil,
                            pictures: [SettingsPicture] = [],
                            keywords: String = "", shows: ((AppSettings) -> Bool)? = nil, on parent: String? = nil,
                            enabled: ((AppSettings) -> Bool)? = nil) -> SettingsRow {
        SettingsRow(title: title, help: help, tile: tile, control: control, pictures: pictures, keywords: keywords,
                    shows: shows ?? always, enabled: enabled ?? always, hangsOn: parent)
    }

    private static func toggle(_ title: String, _ path: WritableKeyPath<AppSettings, Bool>, _ help: String = "",
                               tile: SettingsRow.Tile? = nil, keywords: String = "", shows: ((AppSettings) -> Bool)? = nil,
                               on parent: String? = nil, enabled: ((AppSettings) -> Bool)? = nil) -> SettingsRow {
        row(title, help, .toggle(get: { $0[keyPath: path] }, set: { $0[keyPath: path] = $1 }), tile: tile, keywords: keywords,
            shows: shows, on: parent, enabled: enabled)
    }

    private static func choice<V: Equatable>(_ title: String, _ options: [(String, V)], _ path: WritableKeyPath<AppSettings, V>,
                                             _ help: String = "", tile: SettingsRow.Tile? = nil, pictures: [SettingsPicture] = [], keywords: String = "",
                                             shows: ((AppSettings) -> Bool)? = nil, on parent: String? = nil,
                                             enabled: ((AppSettings) -> Bool)? = nil) -> SettingsRow {
        row(title, help, .choice(titles: options.map(\.0),
                                 get: { s in options.firstIndex { $0.1 == s[keyPath: path] } ?? 0 },
                                 set: { $0[keyPath: path] = options[$1].1 }),
            tile: tile, pictures: pictures, keywords: keywords, shows: shows, on: parent, enabled: enabled)
    }

    /// A choice made over several settings at once.
    private static func choice<V: Equatable>(_ title: String, _ options: [(String, V)], get: @escaping (AppSettings) -> V,
                                             set: @escaping (V, AppSettings) -> AppSettings, _ help: String = "", keywords: String = "",
                                             enabled: ((AppSettings) -> Bool)? = nil) -> SettingsRow {
        row(title, help, .choice(titles: options.map(\.0),
                                 get: { s in options.firstIndex { $0.1 == get(s) } ?? 0 },
                                 set: { $0 = set(options[$1].1, $0) }), keywords: keywords, enabled: enabled)
    }

    private static func slider(_ title: String, _ path: WritableKeyPath<AppSettings, Double>, _ range: ClosedRange<Double>,
                               clamp: @escaping (Double) -> Double, unit: SettingsRow.Unit = .points, step: Double = 1,
                               _ help: String = "", shows: ((AppSettings) -> Bool)? = nil, on parent: String? = nil) -> SettingsRow {
        row(title, help, .slider(range: range, step: step, label: { text(clamp($0[keyPath: path]), unit) },
                                 get: { clamp($0[keyPath: path]) }, set: { $0[keyPath: path] = clamp($1) }), shows: shows, on: parent)
    }

    private static func text(_ value: Double, _ unit: SettingsRow.Unit) -> String {
        let n = Int(value.rounded())
        switch unit {
        case .points: return "\(n) pt"
        case .percent: return "\(n)%"
        case .count: return "\(n)"
        }
    }

    private static func open(_ page: SettingsPage, _ help: String = "", keywords: String = "") -> SettingsRow {
        row(page.title, help, .page(page), keywords: keywords)
    }

    private static func usesToolbar(_ s: AppSettings) -> Bool { s.addressBarPlacement == .toolbar }

    // MARK: Pages

    public static func sections(_ page: SettingsPage) -> [SettingsSection] { all[page] ?? [] }

    /// The pages with each row's icon on it.
    private static let all: [SettingsPage: [SettingsSection]] = {
        var pages = plain
        for page in pages.keys {
            for s in pages[page]!.indices {
                for r in pages[page]![s].rows.indices where pages[page]![s].rows[r].tile == nil {
                    pages[page]![s].rows[r].tile = SettingsIcons.tile(pages[page]![s].rows[r].title, on: page)
                }
            }
        }
        return pages
    }()

    private static let plain: [SettingsPage: [SettingsSection]] = [
        .general: [
            SettingsSection("Pesto", rows: [
                row("Default browser", "Links you click in other apps open in your default browser.", .app(.defaultBrowser)),
                row("Open at login", "Pesto opens by itself when you log in to your Mac.", .app(.openAtLogin), keywords: "startup launch"),
                row("Import from another browser", "Bring over bookmarks, tabs, passwords and extensions.", .button("Import…", .importData),
                    keywords: "arc dia chrome safari bookmarks"),
            ]),
            SettingsSection("Appearance", rows: [
                choice("Theme", WebsiteAppearance.allCases.map { ($0.title, $0) }, \.websiteAppearance,
                       "Light or Dark for Pesto and for websites. Automatic follows your Mac.",
                       pictures: [.themeAutomatic, .themeLight, .themeDark], keywords: "dark mode light appearance"),
                toggle("Darken light websites", \.darkenWebsites, "Websites without a dark look of their own are drawn dark.", keywords: "dark websites mode"),
                row("Sites kept light", "These sites stay as they are while Darken light websites is on.", .button("Edit…", .lightSites),
                    shows: { $0.darkenWebsites }, on: "Darken light websites"),
                row("Page edges", "The space around pages. All the way left, pages touch the window’s edges.",
                    .slider(range: PageEdges.range, step: 1, label: PageEdges.label, get: PageEdges.value, set: { $0 = PageEdges.applied($1, to: $0) }),
                    keywords: "margin edge to edge padding"),
                toggle("Rounded corners", \.edgeToEdgeRoundedCorners, "Pages keep their rounded corners at the window’s edges.",
                       shows: { $0.edgeToEdgeContent }, on: "Page edges"),
            ]),
            SettingsSection("Startup", rows: [
                toggle("Restore windows from last time", \.restoreWindows, "Reopen every window you had open when you quit.", keywords: "session reopen"),
                toggle("Start on a new tab", \.startOnNewTab, "Instead of the tab you used last."),
            ]),
            SettingsSection("New tabs and search", rows: [
                choice("New tab opens", [("Home Page", NewTabOpens.homePage), ("Command Bar", .commandBar), ("Web Page", .webPage)], \.newTabOpens,
                       "The page or panel that ⌘T opens.", pictures: [.newTabHome, .newTabCommandBar, .newTabWebPage]),
                row("Web page", "Leave it empty for Chrome’s new tab page, which an extension can replace.",
                    .text(placeholder: NewTabPage.chromeNewTab, get: { $0.newTabPageAddress }, set: { $0.newTabPageAddress = $1 }),
                    keywords: "address url", shows: { $0.newTabOpens == .webPage }, on: "New tab opens"),
                row("Search engine", "Each profile can have its own, in Profiles.", .app(.searchEngine), keywords: "google duckduckgo kagi"),
                toggle("Search suggestions", \.searchSuggestions, "What you type is sent to your search engine to suggest searches. Off keeps it on your Mac.",
                       keywords: "privacy autocomplete"),
                open(.commandBar),
            ]),
            SettingsSection("Updates", rows: [
                row("Software update", "", .app(.softwareUpdate), keywords: "version new release check upgrade"),
                toggle("Check for updates automatically", \.checksForUpdates, "Once a day, on GitHub. Nothing about you is sent.", keywords: "version release privacy"),
                toggle("Get beta versions", \.betaUpdates, "New features earlier, with more bugs.", keywords: "prerelease preview"),
            ]),
        ],
        .commandBar: [
            SettingsSection(rows: [
                choice("Recent tabs", (CommandBarRowWindow.recentRowChoices + [0]).map { ($0 == 0 ? "None" : "\($0)", $0) }, \.commandBarRecentRows,
                       "Listed before you type."),
                choice("Results", CommandBarRowWindow.rowChoices.map { ("\($0)", $0) }, \.commandBarRows, "Listed as you type."),
                toggle("Only this space’s tabs", \.commandBarCurrentSpaceOnly, "Leave out open tabs of other spaces."),
            ]),
            SettingsSection(rows: [
                row("Quick Actions", "Short words that open an address.", .button("Edit…", .quickActions), keywords: "alias keyword"),
            ]),
        ],
        .tabs: [
            SettingsSection("New tabs", rows: [
                choice("Add new tabs", [("At the top", true), ("At the bottom", false)], \.newTabsAtTop, "Above your other tabs, or below them.",
                       pictures: [.tabsAtTop, .tabsAtBottom], keywords: "new tabs at the top bottom position"),
                toggle("New Tab button above tabs", \.newTabButtonAtTop),
                toggle("Switch to new tabs right away", \.openLinksInForeground, "“Open Link in New Tab” brings the new tab to the front.", keywords: "foreground links"),
                toggle("Background tabs below the current tab", \.backgroundTabsBelowCurrent, "⌘-clicked links open under the tab you’re reading."),
            ]),
            SettingsSection("Tab groups", rows: [
                toggle("⌘-clicking links creates a group", \.groupCommandClickedLinks, "The page and its links go in one folder.", keywords: "folder command"),
                toggle("⌥⇧-click opens links in the group", \.optionShiftClickOpensTabInGroup, "Instead of opening a Peek."),
                toggle("Links from pinned folders stay in them", \.linksStayInPinnedFolders),
            ]),
            SettingsSection("Media", rows: [
                toggle("Picture in Picture when you leave a video", \.autoPictureInPicture, keywords: "pip"),
                toggle("Also when you switch spaces", \.autoPictureInPictureOnSpaceSwitch,
                       shows: { $0.autoPictureInPicture }, on: "Picture in Picture when you leave a video"),
                toggle("Full-screen videos in their own Space", \.fullscreenVideosOwnSpace, "The browser window stays where it is."),
            ]),
            SettingsSection("More", rows: [
                open(.tabSwitching), open(.pinnedTabs), open(.previews), open(.links), open(.peek), open(.splitView), open(.littleWindow),
                open(.containers),
            ]),
        ],
        .tabSwitching: [
            SettingsSection("Closing", rows: [
                toggle("Follow the sidebar’s order", \.followSidebarOrderOnClose, "Closing a tab opens its neighbor instead of the tab you used last."),
                choice("Go to the tab", [("Above", CloseSuccessor.Direction.above), ("Below", .below)], \.sidebarCloseDirection,
                       shows: { $0.followSidebarOrderOnClose }, on: "Follow the sidebar’s order"),
                toggle("Reopen tabs from this space only", \.reopenClosedTabCurrentSpaceOnly, "For ⇧⌘T."),
                toggle("Reopen tabs in the background", \.reopenClosedTabKeepsSelection, "⇧⌘T and ⌘Z don’t switch to the tab they bring back."),
                toggle("Tell me when tabs are archived", \.autoArchiveToast, "How long tabs stay is set in Profiles.", keywords: "auto archive toast"),
            ]),
            SettingsSection("Switching", rows: [
                toggle("⌃Tab stays in the current space", \.recentTabsInCurrentSpace),
                toggle("Ring tabs that come from another space", \.tabSwitcherRingsAcrossSpaces),
                toggle("Switch tabs from behind other apps", \.switchTabsFromBehind, "One click brings Pesto forward and opens the tab."),
            ]),
        ],
        .pinnedTabs: [
            SettingsSection(rows: [
                toggle("Load when Pesto opens", \.loadPinnedTabsOnLaunch, "Pinned tabs load in the background."),
                toggle("Start on their pinned page", \.resetPinnedTabsOnLaunch, "When Pesto opens, pinned tabs go back to the page you pinned."),
                toggle("Renamed tabs show the page you’re on", \.renamedPinnedTabsShowPage, "Once you browse away from the pinned page."),
            ]),
        ],
        .previews: [
            SettingsSection("Show a preview when you hover", rows: [
                toggle("Folders", \.folderPreviews),
                toggle("GitHub pull requests", \.pullRequestPreviews),
                toggle("Google Calendar", \.calendarHoverPreview),
                toggle("Gmail", \.favoritePreviews, keywords: "google mail"),
                toggle("Outlook Calendar", \.outlookCalendarPreviews),
                toggle("Outlook Mail", \.outlookMailPreviews),
                toggle("Notion Calendar", \.notionCalendarPreviews),
                toggle("Recent pages in Linear, Notion and Figma", \.recentPagesPreviews),
            ]),
        ],
        .links: [
            SettingsSection("Links from other apps", rows: [
                toggle("Open in a Little Window", \.openExternalLinksInLittleWindow),
                row("Link rules", "Send links to a space by what their address contains.", .button("Edit…", .airTraffic), keywords: "air traffic control routes"),
            ]),
            SettingsSection("Websites as apps", rows: [
                row("Installed sites", "Each has its own window and Dock icon.", .button("Show…", .installedApps), keywords: "web apps pwa"),
                choice("Links to other sites", WebAppLinkPolicy.allCases.map { ($0.label, $0) }, \.appLinks, "Clicked in an installed site’s window."),
                row("Websites that open links", "Sites like Gmail that open email links instead of an app.", .button("Show…", .linkHandlers),
                    keywords: "mailto protocol handlers"),
            ]),
        ],
        .peek: [
            SettingsSection("Open a Peek", about: "Peek previews a link over the page you’re on, without opening a new tab.", rows: [
                toggle("⇧-clicking a link", \.peekOnShiftClick, keywords: "shift"),
                toggle("Links to other sites from pinned tabs", \.peekLinksToOtherSites),
                toggle("Links to other sites from every tab", \.peekInEveryTab, shows: { $0.peekLinksToOtherSites },
                       on: "Links to other sites from pinned tabs"),
            ]),
            SettingsSection("In a Peek", rows: [
                toggle("Swiping back closes it", \.peekClosesOnBack, "On the first page it opened."),
                toggle("⌘-clicking Expand opens in the same tab", \.peekExpandInSourceTab, "Instead of a new tab."),
                toggle("Hide its toolbar until you need it", \.autoHidePeekToolbar),
            ]),
        ],
        .splitView: [
            SettingsSection("Splits", about: "A split shows several tabs side by side in one window.", rows: [
                choice("Four panes", [("In a row", false), ("In a grid", true)], \.splitGrid, "How a split of four lays out.",
                       pictures: [.panesInARow, .panesInAGrid], keywords: "layout two by two"),
                toggle("Stack panes", \.splitStacks, "Drop a tab on a pane’s top or bottom edge to stack it."),
                toggle("More than four panes", \.splitMorePanes, "Up to \(SplitPaneLimit.more) in a split."),
                toggle("Middle-clicking a link adds a pane", \.splitMiddleClickAddsPane, "In a split."),
            ]),
        ],
        .littleWindow: [
            SettingsSection("Little windows", about: "A small window for one quick page, apart from your tabs.", rows: [
                toggle("Open from any app with its shortcut", \.littleWindowShortcutEverywhere, "⌥⌘N, unless you changed it in Shortcuts."),
                toggle("⌥⌘-clicking a link", \.littleWindowOnOptionCommandClick, "Opens a Little Window. Off, it opens a split."),
                choice("Archive after", LittleWindowArchive.allCases.map { ($0.label, $0) }, \.littleWindowArchiveAfter, "Unused Little Windows close after this long."),
                toggle("Hide its toolbar until you need it", \.autoHideLittleWindowToolbar),
            ]),
        ],
        .containers: [
            SettingsSection("Tab containers", about: "A tab in a container has its own cookies, so you can use two accounts of one site side by side.", rows: [
                toggle("Use tab containers", \.tabContainersEnabled, "Offer containers in the menus of tabs and spaces."),
            ]),
            SettingsSection(.containers),
        ],
        .toolbar: [
            SettingsSection("Address bar", rows: [
                choice("Show in", [("Toolbar", AddressBarPlacement.toolbar), ("Sidebar", .sidebar)], \.addressBarPlacement, "⇧⌘D switches it too.",
                       pictures: [.addressInToolbar, .addressInSidebar],
                       keywords: "placement position"),
                choice("Align", ToolbarOptions.AddressPlace.allCases.map { ($0.title, $0) }, \.toolbar.address, pictures: [.addressLeft, .addressCentered],
                       keywords: "center left address",
                       shows: usesToolbar, on: "Show in"),
                toggle("Show the page’s title", \.toolbar.showsPageTitle, "After the site’s name.", shows: usesToolbar, on: "Show in"),
                toggle("Show the full address", \.toolbarShowsFullURL, "Instead of the site’s name.", keywords: "url", shows: usesToolbar, on: "Show in"),
                toggle("Suggestions under the address", \.suggestionsUnderToolbarAddress, "Off, ⌘L opens the command bar.", shows: usesToolbar, on: "Show in"),
                toggle("Edit the address in place", \.editAddressInPlace, "Click the address to edit it where it is."),
            ]),
            SettingsSection("Look", rows: [
                choice("Height", ToolbarOptions.Height.allCases.map { ($0.title, $0) }, \.toolbar.height,
                       pictures: [.toolbarCompact, .toolbarRegular, .toolbarTall], keywords: "compact tall size"),
                choice("Icon size", ToolbarOptions.IconSize.allCases.map { ($0.title, $0) }, \.toolbar.iconSize),
                toggle("Use the website’s color", \.websiteToolbarColor, "Off, it is black in dark mode and white in light mode.", keywords: "tint"),
                toggle("Line under the toolbar", \.toolbar.showsLine, keywords: "separator divider"),
                toggle("Hide until you need it", \.autoHideToolbar, "It slides in when the pointer reaches the top.", keywords: "auto hide", shows: usesToolbar, on: "Show in"),
                toggle("Slide in without waiting", \.revealToolbarAtOnce, shows: { usesToolbar($0) && $0.autoHideToolbar }, on: "Hide until you need it"),
            ]),
            SettingsSection("Left buttons", rows: ToolbarOptions.Button.navigation.map { button in
                row(button.title, "", .toggle(get: { $0.toolbar.shows(button) }, set: { $0.toolbar.set(button, shown: $1) }),
                    tile: .init(button.symbol, .gray))
            }),
            SettingsSection("Right buttons", note: "Drag to change the order.", rows: [
                row("Toolbar buttons", "", .app(.toolbarButtons),
                    keywords: ToolbarOptions.Button.trailing.map(\.title).joined(separator: " ") + " customize order"),
            ]),
            SettingsSection("Downloads and Add", rows: [
                choice("Downloads button", ToolbarOptions.Downloads.allCases.map { ($0.title, $0) }, \.toolbar.downloads,
                       enabled: { $0.toolbar.shows(.downloads) }),
                toggle("Downloads in the sidebar", \.toolbar.sidebarDownloads, "The button at the top of the sidebar."),
                toggle("“Add” beside the plus", \.toolbar.labelsAdd, keywords: "label", enabled: { $0.toolbar.shows(.add) }),
            ]),
            SettingsSection(rows: [
                row("Start over", "Every button and look of the toolbar as it came.", .button("Reset Toolbar", .resetToolbar), keywords: "reset default"),
            ]),
        ],
        .sidebar: [
            SettingsSection("Layout", rows: [
                choice("Position", [("Left", SidebarSide.left), ("Right", .right)], \.sidebarSide, pictures: [.sidebarLeft, .sidebarRight], keywords: "side"),
                choice("Space name", SpaceHeaderChoice.allCases.map { ($0.title, $0) }, get: SpaceHeaderChoice.init, set: { $0.applied(to: $1) },
                       "When it shows above your tabs.", keywords: "header"),
                toggle("Follow the page’s color", \.sidebarFollowsPage, keywords: "tint"),
                toggle("Translucent", \.translucentSidebar, "The desktop shows through.", keywords: "glass transparent blur"),
                toggle("Show at once when hidden", \.revealHiddenSidebarAtOnce, "The hidden sidebar slides out without a short pause."),
                toggle("Outline when it floats", \.floatingSidebarOutline, "A thin light edge in dark mode."),
            ]),
            SettingsSection("Tabs", rows: [
                slider("Tab height", \.tabHeight, TabSize.heightRange, clamp: TabSize.clampedHeight),
                slider("Text size", \.tabTextSize, TabSize.textRange, clamp: TabSize.clampedText),
                slider("Corners", \.cornerRoundness, CornerRoundness.percentRange, clamp: CornerRoundness.clampedPercent, unit: .percent, step: CornerRoundness.percentStep),
                choice("Glow on the open tab", SelectedTabGlow.allCases.map { ($0.title, $0) }, \.selectedTabGlow),
                toggle("Tab card on hover", \.tabHoverCard, "The tab’s name, address and quick actions."),
                row("Fade tabs that aren’t loaded", "", .checks(UnloadedTabFadeChoice.Kind.allCases.map { kind in
                    SettingsRow.Check(title: kind.title, get: { UnloadedTabFadeChoice($0).kinds.contains(kind) },
                                      set: { s, on in
                                          let now = UnloadedTabFadeChoice(s)
                                          if now.kinds.contains(kind) != on { s = now.toggling(kind).applied(to: s) }
                                      })
                }, label: { UnloadedTabFadeChoice($0).title }), keywords: "sleeping dim"),
            ]),
            SettingsSection("Favorites", rows: [
                row("Per row", "", .slider(range: Double(FavoritesLayout.perRowRange.lowerBound)...Double(FavoritesLayout.perRowRange.upperBound), step: 1,
                                           label: { "\(FavoritesLayout.clampedPerRow($0.favoritesPerRow))" },
                                           get: { Double(FavoritesLayout.clampedPerRow($0.favoritesPerRow)) },
                                           set: { $0.favoritesPerRow = FavoritesLayout.clampedPerRow(Int($1.rounded())) }), keywords: "favorites columns"),
                toggle("Stretch the last row", \.stretchLastFavoritesRow, "A short last row fills the width."),
                toggle("Outline in the site’s colors", \.favoriteLogoOutline, "On the open favorite."),
                row("Share across spaces", "Spaces with the same profile have the same favorites.", .app(.shareFavorites), keywords: "favorites"),
                toggle("Fit more in a narrow sidebar", \.narrowSidebar, "Smaller tiles under 200 pt."),
            ]),
            SettingsSection("Spaces", rows: [
                toggle("Swipe to switch spaces", \.swipeBetweenSpaces, "Two fingers sideways over the sidebar.", keywords: "gesture trackpad"),
                toggle("Haptic feedback when switching", \.hapticFeedbackOnSpaceSwipe),
            ]),
            SettingsSection("More", rows: [open(.folders), open(.player), open(.glass)]),
        ],
        .folders: [
            SettingsSection(rows: [
                toggle("Open folders on cards", \.folderCards, "An open folder sits on a card in its color."),
                toggle("Site icons on folders", \.siteIconsOnFolders, "A folder shows its first tab’s icon.", shows: { $0.folderCards }, on: "Open folders on cards"),
                toggle("Loaded tabs stay in sight", \.showLoadedTabsInClosedFolders, "When their folder is closed."),
                toggle("New folders at the top", \.newFoldersAtTop, "Above your pinned tabs."),
                toggle("Emoji and more icons", \.moreFolderIcons, "In a folder’s Change Icon menu."),
            ]),
        ],
        .player: [
            SettingsSection(rows: [
                toggle("Show in the sidebar", \.sidebarPlayer, "What other tabs are playing.", keywords: "media music"),
                choice("Style", [("Simple", false), ("With artwork", true)], \.playerWithArtwork, "Artwork comes with progress and 15-second skips.",
                       pictures: [.playerSimple, .playerArtwork], keywords: "show artwork cover", shows: { $0.sidebarPlayer }, on: "Show in the sidebar"),
                toggle("Use the space’s color", \.playerInSpaceColor, shows: { $0.sidebarPlayer }, on: "Show in the sidebar"),
            ]),
        ],
        .glass: [
            SettingsSection(note: "Needs macOS 26 or later.", rows: [
                choice("Sidebar controls", GlassControlsChoice.allCases.map { ($0.title, $0) }, get: GlassControlsChoice.init, set: { $0.applied(to: $1) },
                       "Favorites, the address field and the player."),
                toggle("Only on active items", \.sidebarGlassActiveOnly, shows: usesTintedGlass, on: "Sidebar controls"),
                toggle("Without color", \.sidebarGlassMonochromeTint, "The open favorite has the tab’s neutral fill.", keywords: "monochrome tint",
                       shows: { usesTintedGlass($0) && $0.sidebarGlassActiveOnly }, on: "Only on active items"),
                slider("Opacity", \.sidebarGlassOpacity, 0...100, clamp: AppSettings.clampedSidebarGlassOpacity, unit: .percent, step: AppSettings.sidebarGlassOpacityStep,
                       shows: usesTintedGlass, on: "Sidebar controls"),
            ]),
        ],
        .privacy: [
            SettingsSection("Content blocking", rows: [
                toggle("Block ads and trackers", \.blocksAdsAndTrackers, "You can turn it off for a single site.", tile: .init("hand.raised.fill", .red), keywords: "adblock"),
                choice("Strength", [("Standard", AdBlockingLevel.standard), ("Strict", .strict)], \.adBlockingLevel,
                       "Strict blocks more and breaks a page now and then.", tile: .init("shield.fill", .orange), keywords: "blocking level",
                       shows: { $0.blocksAdsAndTrackers }, on: "Block ads and trackers"),
                toggle("Block cookie banners", \.blockCookieBanners, tile: .init("xmark.rectangle.fill", .yellow), keywords: "consent"),
                toggle("Fingerprinting protection", \.fingerprintingProtection, "Adds faint noise to what sites use to recognize your Mac.",
                       tile: .init("touchid", .purple)),
                open(.blockLists, "Choose lists one by one, add your own or write filters.", keywords: "easylist filters"),
            ]),
            SettingsSection("Connection", rows: [
                toggle("Always use secure connections", \.httpsOnly, "A warning shows when a site has no HTTPS.", tile: .init("lock.fill", .green), keywords: "https"),
                row("Secure DNS", "Encrypted lookups of site addresses.", .app(.secureDNS), tile: .init("network", .blue), keywords: "dns over https"),
            ]),
            SettingsSection("Data", rows: [
                row("Passkeys", "Passkeys saved on this Mac.", .app(.passkeys), tile: .init("person.badge.key.fill", .gray)),
                toggle("Share your space’s colors with websites", \.shareThemeWithWebsites, tile: .init("paintpalette.fill", .indigo), keywords: "theme data"),
                row("Clear browsing data", "History, cookies and cache of this space’s profile.", .button("Clear…", .clearBrowsingData),
                    tile: .init("trash.fill", .red), keywords: "history cookies cache delete"),
            ]),
        ],
        .blockLists: [SettingsSection(.blockLists)],
        .profiles: [SettingsSection(.profiles)],
        .profile: [SettingsSection(.profile)],
        .extensions: [
            SettingsSection(.extensions),
            SettingsSection("Look", rows: [
                toggle("Attach popups to their icon", \.extensionPopupsAttachedToIcon, "Popups point at their button."),
                toggle("Side panel’s name above its page", \.sidePanelHeaderAbove),
            ]),
        ],
        .shortcuts: [SettingsSection(.shortcuts)],
        .advanced: [
            SettingsSection(rows: [
                toggle("Sound effects", \.soundEffects, tile: .init("speaker.wave.2.fill", .blue)),
                toggle("Haptic feedback when moving tabs", \.hapticFeedbackOnReorder, tile: .init("hand.tap.fill", .purple)),
                toggle("Move the window by the top of a page", \.pageTopWindowDrag, tile: .init("arrow.up.and.down.and.arrow.left.and.right", .teal), keywords: "drag"),
            ]),
            SettingsSection(rows: [
                toggle("Warn before quitting", \.warnBeforeQuitting, tile: .init("exclamationmark.triangle.fill", .orange), keywords: "quit",
                       enabled: { !$0.keepInMenuBar }),
                toggle("Keep in the menu bar", \.keepInMenuBar, "⌘Q closes the windows and leaves Pesto in the menu bar.",
                       tile: .init("menubar.arrow.up.rectangle", .gray), keywords: "quit background"),
            ]),
            SettingsSection(rows: [
                open(.memory), open(.data, keywords: "export backup sync folder"), open(.performance, keywords: "reports freezes"),
            ]),
            SettingsSection("Chromium", rows: [
                toggle("Extensions and DevTools", \.chromeEngine, "Applies after you restart Pesto.", keywords: "chrome engine developer"),
            ]),
            SettingsSection("Pesto", rows: [
                row("Version", "", .button("Copy", .copyVersion), keywords: "about build"),
                row("Diagnostics", "A file for a bug report. Nothing is sent.", .button("Export…", .exportDiagnostics)),
            ]),
        ],
        .memory: [
            SettingsSection("Memory", note: "Tabs that play sound, record or hold text you typed always stay in memory.", rows: [
                toggle("Free memory from unused tabs", \.tabSleepTimerEnabled, "They reload when you open them.", keywords: "sleep discard"),
                choice("After", TabSleepThreshold.allCases.map { ($0.label, $0) }, \.tabSleepAfter, shows: { $0.tabSleepTimerEnabled }, on: "Free memory from unused tabs"),
                toggle("Free memory when the Mac runs short", \.tabSleepOnMemoryPressure, "The tabs hidden the longest go first."),
                row("Sites that stay active", "They never sleep.", .button("Edit…", .keepActiveSites), keywords: "keep awake"),
            ]),
            SettingsSection("Power", rows: [
                choice("Power saving", PowerSaving.allCases.map { ($0.title, $0) }, \.powerSaving, "Windows drop their shadow to save power.", keywords: "battery"),
            ]),
        ],
        .data: [SettingsSection(.data)],
        .performance: [SettingsSection(.performance)],
    ]

    private static func usesTintedGlass(_ s: AppSettings) -> Bool { s.liquidGlassSidebarControls && s.glassStyle == .tinted }

    /// A right-hand toolbar button's row, one of those `SettingsAppControl.toolbarButtons` stands for.
    public static func toolbarRow(_ button: ToolbarOptions.Button) -> SettingsRow {
        row(button.title, "", .toggle(get: { $0.showsToolbarButton(button) }, set: { $0.setToolbarButton(button, shown: $1) }),
            tile: .init(button.symbol, .gray))
    }

    /// The row with this title on `page`.
    public static func row(_ title: String, on page: SettingsPage) -> SettingsRow? {
        sections(page).lazy.flatMap(\.rows).first { $0.title == title }
    }

    /// Where a search result goes and the row it lights there: the row it hangs on while it is hidden.
    public static func target(for entry: SettingsEntry, in settings: AppSettings) -> (page: SettingsPage, highlight: String?) {
        var title: String? = entry.title
        while let t = title, let r = row(t, on: entry.page), !r.shows(settings) { title = r.hangsOn }
        return (entry.page, entry.listed ? nil : title)
    }

    /// The tile a search result on `page` has when it has none of its own: the one of the row that opens the page, or its section's icon.
    public static func tile(of page: SettingsPage) -> SettingsRow.Tile {
        let opener = page.parent.flatMap { sections($0).lazy.flatMap(\.rows).first { if case .page(page) = $0.control { return true } else { return false } } }
        return opener?.tile ?? .init(page.symbol, .gray)
    }

    /// Chromium's settings page, under the list of sections on every page.
    public static let chromium = SettingsEntry(page: .advanced, section: "", title: "Chromium Settings", detail: "chrome languages fonts own", listed: true,
                                               tile: .init("globe", .gray), command: .chromiumSettings)

    // MARK: Search

    /// What search looks through: every row, every page, and what the lists the window draws itself hold.
    public static let entries: [SettingsEntry] = {
        var out: [SettingsEntry] = []
        for page in SettingsPage.allCases where page != .profile {
            out.append(SettingsEntry(page: page, section: "", title: page.title, detail: "", listed: true))
        }
        for page in SettingsPage.allCases {
            for section in sections(page) {
                for row in section.rows {
                    if case .page = row.control { continue }
                    out.append(SettingsEntry(page: page, section: section.title, title: row.title, detail: row.help + " " + row.keywords, tile: row.tile))
                }
            }
        }
        for (page, titles) in listed {
            for (title, detail) in titles { out.append(SettingsEntry(page: page, section: "", title: title, detail: detail, listed: true)) }
        }
        out.append(chromium)
        return out
    }()

    /// Things in the lists the window draws itself. A profile's own settings are found on Profiles, which lists them.
    private static let listed: [(SettingsPage, [(String, String)])] = [
        (.profiles, [("Create Profile…", "new"), ("Archive tabs after", "auto archive profile"), ("Download location", "folder ask where to save"),
                     ("New documents", "docs notion"), ("Website languages", "translate"), ("Check spelling while typing", "spell"),
                     ("Custom search engines", "site search"), ("Passwords", "logins"), ("Notifications", "sites permissions")]),
        (.extensions, [("Add an extension", "chrome web store unpacked crx"), ("Live folder plugins", "plugin")]),
        (.shortcuts, [("Reset All Shortcuts", "keyboard default"), ("Extension Shortcuts…", "keyboard")]),
        (.blockLists, [("My filters", "custom rules"), ("Add List…", "subscription")]),
        (.data, [(SettingsPage.syncSwitch, "dropbox onedrive icloud drive"), ("Export spaces and pinned tabs", "bookmarks html"),
                 ("Export spaces and tabs as text", "markdown"), ("Settings file", "export import backup")]),
        (.performance, [("Record performance", "freezes cpu memory")]),
    ]
}

public extension AppSettings {
    /// The now-playing card in the space's colour (`nowPlayingTint`) as a switch.
    var playerInSpaceColor: Bool {
        get { nowPlayingTint == .theme }
        set { nowPlayingTint = newValue ? .theme : .arc }
    }

    /// The slim player with artwork (`nowPlayingStyle`) as a switch.
    var playerWithArtwork: Bool {
        get { nowPlayingStyle == .island }
        set { nowPlayingStyle = newValue ? .island : .arc }
    }

    /// Whether the toolbar may show `button`. Reader has a setting of its own from before the others.
    func showsToolbarButton(_ button: ToolbarOptions.Button) -> Bool {
        button == .reader ? showReaderButton : toolbar.shows(button)
    }

    mutating func setToolbarButton(_ button: ToolbarOptions.Button, shown: Bool) {
        if button == .reader { showReaderButton = shown } else { toolbar.set(button, shown: shown) }
    }

    /// Settings ▸ Toolbar ▸ Reset Toolbar: what that page sets, as a new install has it. Where the address bar is stays.
    mutating func resetToolbar() {
        let new = AppSettings()
        toolbar = new.toolbar
        showReaderButton = new.showReaderButton
        toolbarShowsFullURL = new.toolbarShowsFullURL
        suggestionsUnderToolbarAddress = new.suggestionsUnderToolbarAddress
        editAddressInPlace = new.editAddressInPlace
        websiteToolbarColor = new.websiteToolbarColor
        autoHideToolbar = new.autoHideToolbar
        revealToolbarAtOnce = new.revealToolbarAtOnce
    }
}
