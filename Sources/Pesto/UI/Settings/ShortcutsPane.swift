import AppKit
import SwiftUI

/// Settings ▸ Shortcuts: a card with a search field (an action's name, or its keys as words: "command e") over the list of
/// actions with their keys, and beside it the chosen action's keys as big caps, its name and what it does, who gets its
/// keys when a page wants them too (bug-374), and a way back to its default.
struct ShortcutsPane: View {
    let nav: SettingsNavigation
    let actions: SettingsActions
    @Environment(KeyBindingRegistry.self) private var bindings
    @Environment(SidebarStore.self) private var store
    @State private var query = ""
    @State private var selectedID: String?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            list
            detail
        }
        .padding(SettingsMetrics.paneInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear(perform: openRequested)
        .onChange(of: nav.shortcut) { _, _ in openRequested() }
    }

    /// Use Both's "Edit the shortcut" opens the pane on its action.
    private func openRequested() {
        guard let id = nav.shortcut else { return }
        nav.shortcut = nil
        query = ""
        selectedID = id
    }

    // MARK: List

    /// Every action but Help's, by name; the ones the user changed first, as Arc's "Customized Shortcuts".
    private var visible: [(title: String, actions: [KeyAction])] {
        // The commands of cards only while Open folders on cards is on (TabGroupEdits.offers).
        let cards = store.settings.folderCards
        let all = bindings.actions.filter {
            $0.section != .help && TabGroupEdits.offers(action: $0.id, cards: cards)
                && ShortcutSearch.matches(query, name: $0.name, shortcuts: $0.shortcuts)
        }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let customized = all.filter { bindings.isOverridden($0.id) }
        let rest = all.filter { !bindings.isOverridden($0.id) }
        return [("Customized Shortcuts", customized), ("Default Shortcuts", rest)].filter { !$0.1.isEmpty }
    }

    private func conflicts(of a: KeyAction) -> [KeyAction] {
        guard let s = a.primary else { return [] }
        // A key shared with a command cards hide while they are off is no conflict (TabGroupEdits.offers).
        let cards = store.settings.folderCards
        return bindings.actions.filter { $0.id != a.id && $0.shortcuts.contains(s) && TabGroupEdits.offers(action: $0.id, cards: cards) }
    }

    private var list: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.secondary)
                TextField("", text: $query, prompt: Text("Name or keys, like “Command E”").foregroundStyle(.secondary))
                    .textFieldStyle(.plain).font(.system(size: 13))
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain)
                        .accessibilityLabel("Clear")
                }
            }
            .padding(.horizontal, 12).frame(height: 38)
            Rectangle().fill(Color.settingsHairline).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(visible, id: \.title) { group in
                            if visible.count > 1 || group.title != "Default Shortcuts" {
                                Text(group.title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                                    .padding(.leading, 14).frame(height: 26, alignment: .bottomLeading).padding(.bottom, 4)
                            }
                            ForEach(group.actions, id: \.id) { a in row(a).id(a.id) }
                        }
                    }
                    .padding(.vertical, 6)
                }
                .onAppear { if let selectedID { proxy.scrollTo(selectedID, anchor: .center) } }
                .onChange(of: selectedID) { _, id in if query.isEmpty, let id { proxy.scrollTo(id) } }
            }
        }
        .frame(width: 310)
        .frame(maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: SettingsMetrics.cardCorner, style: .continuous))
        .settingsCardLook()
        .frame(width: 310)
    }

    /// The list's key chips: dark in dark mode, as Arc's (bug-2156, PestoCore ShortcutChipStyle).
    private var chip: ShortcutChipStyle { ShortcutChipStyle.style(dark: colorScheme == .dark) }
    private static func color(_ t: ShortcutChipStyle.Tone) -> Color { Color(white: t.white, opacity: t.alpha) }

    private func row(_ a: KeyAction) -> some View {
        ShortcutRow(name: a.name, keys: a.shortcuts.map(\.display).joined(separator: "  "), selected: a.id == selectedID,
                    fill: Self.color(chip.fill), ink: Self.color(chip.keys)) { selectedID = a.id }
    }

    // MARK: Detail

    private var chosen: KeyAction? { selectedID.flatMap { bindings.action($0) } }

    private var detail: some View {
        let a = chosen
        let caps: [String] = a.map { $0.primary?.caps ?? [] } ?? ["⌘", "☺"]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach(Array((caps.isEmpty ? ["", ""] : caps).prefix(4).enumerated()), id: \.offset) { _, cap in
                    BigKeyCap(glyph: cap, dim: a != nil && caps.isEmpty, side: caps.count > 3 ? 44 : 52)
                }
            }
            Text(a?.name ?? "Your shortcuts").font(.system(size: 15, weight: .bold))
                .padding(.top, 18)
            Text(a.map { ShortcutDescriptions.text(for: $0) } ?? "Pick an action to change its keys, or to choose whether Pesto or the website gets them.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            if let a {
                ShortcutRecorder(action: a).padding(.top, 14)
                let c = conflicts(of: a)
                if !c.isEmpty {
                    Text((c.count == 1 ? "This shortcut conflicts with another shortcut: " : "This shortcut conflicts with other shortcuts: ")
                         + c.map(\.name).joined(separator: ", "))
                        .font(.system(size: 11)).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                }
                if !a.shortcuts.isEmpty { priority(a) }
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                if let a {
                    Button("Reset to Default") { bindings.resetShortcuts(for: a.id) }
                        .disabled(!bindings.isOverridden(a.id))
                } else {
                    Button("Reset All Shortcuts") { bindings.resetOverrides() }
                        .disabled(!bindings.actions.contains { bindings.isOverridden($0.id) })
                }
                Menu {
                    Button("Remove Shortcut") { if let a { bindings.setShortcuts([], for: a.id) } }
                        .disabled(a == nil || a?.shortcuts.isEmpty == true)
                    Divider()
                    Button("Reset All Shortcuts") { bindings.resetOverrides() }
                    Button("Essential Shortcuts") { actions.essentialShortcuts() }
                    Button("Extension Shortcuts…") { actions.openURL("chrome://extensions/shortcuts") }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 11, weight: .bold))
                        .frame(width: 24, height: SettingsMetrics.buttonHeight)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(nsColor: SettingsPalette.button)))
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Arc 1.172.2: under a rule, a pop-up of who gets the keys when the page wants them too, and a
    /// line saying what that means. Only for an action with a shortcut.
    private func priority(_ a: KeyAction) -> some View {
        let p = bindings.priority(of: a.id)
        return VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Color.settingsHairline).frame(height: 1)
                .padding(.top, 22)
            SettingsMenuPicker("Priority", options: ShortcutPriority.allCases.map { ($0.title, $0) },
                               selection: Binding(get: { p }, set: { bindings.setPriority($0, for: a.id) }), maxWidth: 210)
            .padding(.top, 16)
            Text(p.subtitle)
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
    }
}

/// An action in the list: its name, and each of its keys on a chip.
private struct ShortcutRow: View {
    let name: String
    let keys: String
    let selected: Bool
    let fill: Color
    let ink: Color
    let pick: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 8) {
                Text(name).font(.system(size: 13)).lineLimit(1)
                Spacer(minLength: 8)
                if !keys.isEmpty {
                    Text(keys).font(.system(size: 12, weight: .medium)).foregroundStyle(selected ? Color.white : ink)
                        .padding(.horizontal, 7).frame(height: 20)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(selected ? Color.white.opacity(0.18) : fill))
                }
            }
            .foregroundStyle(selected ? Color.white : Color.primary)
            .padding(.horizontal, 8)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(nsColor: selected ? SettingsPalette.selection : SettingsPalette.hoveredRow).opacity(selected || hovered ? 1 : 0)))
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(name)
        .accessibilityValue(keys)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// One of the big keys over a shortcut's name: a light cap on a darker rim, in the Mac's accent colour as Arc's (bug-2156).
struct BigKeyCap: View {
    let glyph: String
    var dim = false
    var side: CGFloat = 64

    /// The keys' colours for the accent colour now (PestoCore ShortcutKeyCapColors).
    static var colors: ShortcutKeyCapColors {
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        return ShortcutKeyCapColors(accent: RGB(Double(accent.redComponent), Double(accent.greenComponent), Double(accent.blueComponent)))
    }

    private static func color(_ c: RGB) -> Color { Color(.sRGB, red: c.r, green: c.g, blue: c.b) }

    var body: some View {
        let keys = Self.colors
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Self.color(keys.rim))
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(colors: [Self.color(keys.capTop), Self.color(keys.capBottom)], startPoint: .top, endPoint: .bottom))
                .padding(.init(top: 4, leading: 4, bottom: 8, trailing: 4))
            Group {
                if glyph == "☺" { Image(systemName: "face.smiling").font(.system(size: 26 * side / 64, weight: .semibold)) }
                else { Text(glyph).font(.system(size: (glyph.count > 2 ? 20 : 30) * side / 64, weight: .bold)) }
            }
            .foregroundStyle(Self.color(keys.glyph))
            .offset(y: -2)
        }
        .frame(width: side, height: side)
        .opacity(dim ? 0.4 : 1)
        .accessibilityHidden(true)
    }
}

/// Records a new shortcut: click it, then press the new keys; Esc cancels, ⌫ removes the shortcut.
struct ShortcutRecorder: View {
    let action: KeyAction
    @Environment(KeyBindingRegistry.self) private var bindings
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button {
            recording ? stop() : start()
        } label: {
            Text(recording ? "Press keys…" : (action.shortcuts.isEmpty ? "Record Shortcut" : "Change Shortcut"))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(recording ? Color.settingsAccent : Color.primary)
                .frame(maxWidth: .infinity)
                .frame(height: SettingsMetrics.controlHeight)
                .background(RoundedRectangle(cornerRadius: 5.5, style: .continuous).fill(Color.primary.opacity(0.1)))
                .overlay(RoundedRectangle(cornerRadius: 5.5, style: .continuous).strokeBorder(recording ? Color.settingsAccent : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Click, then press the new shortcut. Esc cancels, ⌫ removes it.")
        .onChange(of: action.id) { _, _ in stop() }
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            handle(e)
            return nil
        }
    }

    private func stop() {
        recording = false
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
    }

    private func handle(_ e: NSEvent) {
        switch Shortcut.recordingStep(keyCode: e.keyCode, modifiers: e.modifierFlags.rawValue) {
        case .cancel: stop(); return                                        // esc
        case .clear: bindings.setShortcuts([], for: action.id); stop(); return  // ⌫ / ⌦
        case .record: break                                                 // ⇧⎋ and the like too (bug-855)
        }
        guard let s = Shortcut.from(event: e) else { return }
        bindings.setShortcuts([s], for: action.id)
        stop()
    }
}

/// One-line descriptions for the detail column (Dia: "Create a new tab.").
@MainActor
enum ShortcutDescriptions {
    static func text(for a: KeyAction) -> String {
        if let description = LiveFolderPluginStore.shared.entry(forCommand: a.id)?.package.manifest.command?.description { return description }
        if let t = table[a.id] { return t }
        if a.id.hasPrefix("item"), let n = a.id.dropFirst(4).first { return "Switch to the \(n). item in the sidebar. A split counts as one." }
        if a.id.hasPrefix("space"), let n = a.id.dropFirst(5).first { return "Switch to the \(n). space." }
        if a.id.hasPrefix("moveTabToSpace"), let n = a.id.dropFirst(14).first { return "Move the current tab, or a Little Window's page, to the \(n). space and switch to it." }
        return a.name + "."
    }

    private static let table: [String: String] = [
        "newTab": "Create a new tab.",
        "newWindow": "Open a new window.",
        "newIncognitoWindow": "Open a window that keeps no history, cookies or tabs once closed.",
        "newLittleWindow": "Open a small, disposable window for a quick look.",
        "reopenClosedTab": "Bring back the tab you closed last.",
        "editURL": "Open the command bar to search or enter a URL.",
        "newFolder": "Create a folder in the sidebar.",
        "newSpace": "Create a new space.",
        "closeWindow": "Close the current window.",
        "closeTab": "Close the current tab.",
        "capturePage": "Take a screenshot of the page.",
        "print": "Print the page.",
        "installApp": "Make the page an app of its own, with its own window and Dock icon.",
        "copyURL": "Copy the page’s URL.",
        "copyURLMarkdown": "Copy the page’s title and URL as a Markdown link.",
        "pasteAndGo": "Open the copied link as a new tab, or search the copied text. In a text field it just pastes.",
        "find": "Search for text on the page.",
        "findNext": "Jump to the next match.",
        "findPrevious": "Jump to the previous match.",
        "toggleSidebar": "Show or hide the sidebar.",
        "toggleToolbar": "Show or hide the toolbar above the page.",
        "focusMode": "Hide the sidebar and toolbar together. Move the pointer to an edge to bring one back.",
        "newNote": "Open a private note, saved on this Mac only.",
        "readerMode": "Show the page’s article alone as clean text, or go back to the page.",
        "toggleDarkWebsites": "Turn Dark websites on or off: light sites drawn dark while websites are in dark mode.",
        "toggleDarkWebsiteForSite": "Draw the current site dark, or keep it light as it draws itself.",
        "stop": "Stop loading the page.",
        ExitShortcut.id: ExitShortcut.summary,
        "reload": "Reload the page.",
        "hardReload": "Reload the page, ignoring cached content.",
        "clearCache": "Clear the browser cache and reload the page.",
        "clearCookies": "Clear this site’s cookies and reload the page.",
        "clearSiteData": "Clear everything this site stores and reload the page, ignoring cached content.",
        "openPasswords": "Open this space’s saved passwords, searched for the site you’re on.",
        "toggleDeveloperMode": "Show the full URL and developer tools for this site.",
        "resetZoom": "Return the page to its actual size.",
        "zoomIn": "Make the page larger.",
        "zoomOut": "Make the page smaller.",
        "viewSource": "Show the page’s source.",
        "devTools": "Open the developer tools.",
        "inspectElement": "Open the developer tools on the Elements panel.",
        "jsConsole": "Open the developer tools on the Console panel.",
        "pictureInPicture": "Pop the playing video out into a floating window.",
        "addSplitView": "Open another page beside this one.",
        "addRightSplit": "Open another page to the right of the focused pane.",
        "addBottomSplit": "Open another page below the focused pane.",
        "minimizeSplitPane": "Put the focused split pane away in a small picture in the corner.",
        "closeSplitPane": "Close the focused split pane.",
        "separateFromSplit": "Move the page out of the split view into its own tab.",
        "expandSplitPane": "Give the focused split pane the window, leaving the other panes narrow.",
        "flipSplitOrientation": "Switch the split view between side by side and stacked.",
        "nextSplitPane": "Focus the next split pane.",
        "previousSplitPane": "Focus the previous split pane.",
        "focusPaneLeft": "Focus the pane to the left in the split view.",
        "focusPaneRight": "Focus the pane to the right in the split view.",
        "focusPaneUp": "Focus the pane above in the split view.",
        "focusPaneDown": "Focus the pane below in the split view.",
        "nextSpace": "Switch to the next space.",
        "previousSpace": "Switch to the previous space. On the first space, go to the last one.",
        "renameSpace": "Give the current space a new name.",
        "changeProfile": "Pick the profile the space’s sign-ins, cookies and extensions come from.",
        "deleteSpace": "Delete the current space.",
        "pinTab": "Pin the tab or unpin it.",
        "nextTab": "Switch to the next tab.",
        "previousTab": "Switch to the previous tab.",
        "recentTab": "Open the tab switcher and cycle through recent tabs, like ⌘Tab for apps.",
        "recentTabBackward": "Cycle backwards through recent tabs in the tab switcher.",
        "recentTabAllSpaces": "Open the tab switcher on recent tabs from every space. Picking one goes to its space; a quick tap goes back.",
        "recentTabAllSpacesBackward": "Cycle backwards through recent tabs from every space.",
        "clearToday": "Close the tabs you haven’t pinned, except the open one. Again closes that one too if it isn’t playing.",
        "favoriteTab": "Add the tab to the favorites grid.",
        "renameTab": "Give the tab a name of your own.",
        "duplicateTab": "Open a copy of the tab.",
        "openTabInLittleWindow": "Open the tab’s page in a Little Window. The tab stays where it is.",
        "newGroupWithTab": "Put the current tab in a new group in its place, with the group’s name ready to type.",
        "newTabInGroup": "Open a new tab at the end of the current tab’s group or folder.",
        "resetTab": "Return a pinned tab to its original URL.",
        "unloadTab": "Close the open tab’s page to free memory. The tab stays, and loads again when you open it.",
        "muteTab": "Mute or unmute the tab.",
        "pauseAllMedia": "Pause the audio and video playing in every window, space and profile. Sleeping tabs stay asleep, and nothing starts playing again by itself.",
        "goBack": "Go back a page.",
        "goForward": "Go forward a page.",
        "viewArchive": "Open the browsing history of this space’s profile.",
        "searchTabs": "Search open tabs, closed tabs and history.",
        "viewDownloads": "Show your downloads.",
        "promoteLittleWindow": "Move the Little Window’s or Peek’s page into the space its Open in button names.",
        "closeLittleWindows": "Close all Little Windows.",
        "settings": "Open Settings.",
        "setDefaultBrowser": "Make Pesto the default browser.",
        "importData": "Bring tabs, spaces and extensions over from Arc or Dia.",
        "rebuildArcProfiles": "Put spaces imported from Arc back on their Arc profiles, with their sign-ins and extensions.",
        "clearBrowsingData": "Delete history, cookies and cached files with Chrome’s dialog.",
        "languageSettings": "Choose the languages websites show their pages in, for this space’s profile.",
    ]
}
