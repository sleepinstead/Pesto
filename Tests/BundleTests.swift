import PestoCore
import Foundation

var s = AppSettings()
precondition(s.pageMargin == 5 && s.showToolbar && !s.autoHideToolbar)
precondition(!s.searchSuggestions && !s.shareThemeWithWebsites)
for docked in [false, true] {
    for edge in [false, true] {
        precondition(!CardFill.fillsWindow(edgeToEdge: edge, fullScreen: true, sidebarShown: docked))
        precondition(CardFill.cornerRadius(edgeToEdge: edge, roundedCorners: false, fullScreen: true, sidebarShown: docked, radius: 7) == 7)
    }
}
func background(_ dark: Bool, _ color: String?) -> String {
    s.toolbarBackground(macDark: dark, reported: color, remembered: nil, canvas: dark ? "#000000" : "#FFFFFF")
}
precondition(background(true, "#DACAFE") == "#000000")
precondition(background(false, "#DACAFE") == "#FFFFFF")
s.websiteToolbarColor = true
let loaded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
precondition(loaded.websiteToolbarColor && loaded.pageMargin == 5)
precondition(background(false, "#145A69") == "#145A69")
precondition(background(true, "none") == "#000000")
precondition(background(false, nil) == "#FFFFFF")
print("Pesto defaults, toolbar colors, settings persistence, and fullscreen margins passed.")
precondition(PaneBar.height == 42)
for sidebar in [false, true] {
    // The window's lights stay in the toolbar in full screen too, as Dia's do.
    precondition(PaneBar.windowControlsInset(fullscreen: true, split: false, sidebarShown: sidebar) == (sidebar ? 0 : 73))
}
precondition(PaneBar.windowControlsInset(fullscreen: false, split: false, sidebarShown: false) == 73)
precondition(PaneBar.windowControlsInset(fullscreen: false, split: false, sidebarShown: true) == 0)
for settingsOpen in [false, true] {
    let active = SidebarBackdrop.windowActive(appActive: true, miniaturized: false,
        holdsKeyOrMain: !settingsOpen, activeAppearance: !settingsOpen, fullscreen: true)
    precondition(active)
    let backdrop = SidebarBackdrop.resolve(solid: true, active: active, fullscreen: true,
        reduceTransparency: false, tintAvailable: true,
        vibrant: .init(dim: 0.6, liftTop: 0.1, liftBottom: 0.1, dimInactive: 1, liftInactive: 0),
        oneColour: true, macOSDark: true)
    precondition(backdrop.source == .desktopTint)
    precondition(backdrop.dim == SidebarBackdrop.solidActiveDarkOneColour.dim)
}
precondition(!SidebarBackdrop.windowActive(appActive: true, miniaturized: false, holdsKeyOrMain: false))
print("Window controls and shared fullscreen background passed with Settings open and closed.")

for page in ["settings/help", "newtab/", "extensions", "history", "version/", "flags/#smooth-scrolling"] {
    let engine = "chrome://" + page
    let visible = "pesto://" + page
    precondition(ChromePageAddress.display(engine) == visible)
    precondition(TypedURL.fromInput(visible) == engine)
    precondition(ChromePageAddress.query(engine) == visible)
    precondition(NewTabPage.address(typed: visible) == engine)
}
precondition(ChromePageAddress.display("https://example.com/chrome://settings") == "https://example.com/chrome://settings")
precondition(ChromePageAddress.display("chrome-extension://abc/popup.html") == "chrome-extension://abc/popup.html")
precondition(!AppMenu.sections.joined().contains { $0 == "sharePesto" })
precondition(HelpMenuLinks.all.compactMap(\.url).allSatisfy { $0.hasPrefix("chrome://") || $0.hasPrefix("file:") })
precondition(FirstLaunchIntro.mark(at: FirstLaunchIntro.Beat.settle.upperBound)?.rect == FirstLaunchIntro.coverMark)
let bundledPlugin = Data(#"{"id":"pesto.github","settings":{},"filters":[],"state":{},"sessionOrigins":[]}"#.utf8)
let folderPlugin = try JSONDecoder().decode(LiveFolderPluginConfiguration.self, from: bundledPlugin)
precondition(folderPlugin.id == "pesto.github")
let folderData = try JSONEncoder().encode(folderPlugin)
precondition(String(decoding: folderData, as: UTF8.self).contains("pesto.github"))
print("Pesto addresses, help, first-launch artwork, and live folder identifiers passed.")
let sampleFolder = FolderShareLink.Folder(title: "Local", items: [.link(title: "Example", url: "https://example.org/")])
let shareLink = FolderShareLink.url(for: sampleFolder)!
precondition(shareLink.hasPrefix("pesto-share://local/folder#"))
precondition(TypedURL.fromInput(shareLink) == shareLink)
precondition(FolderShareLink.folder(from: shareLink) == sampleFolder)
print("Local Pesto folder sharing round-trip passed.")
