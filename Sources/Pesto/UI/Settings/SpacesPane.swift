import AppKit
import SwiftUI

/// Settings ▸ Spaces: each space with its profile, which opens its own page. What a space's right-click menu had and is
/// seldom changed is there (the owner, 24 Dec 2026).
struct SpacesPane: View {
    let nav: SettingsNavigation
    @Environment(SidebarStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsCard {
                ForEach(Array(store.orderedSpaces.enumerated()), id: \.element.id) { i, space in
                    if i > 0 { SettingsCardDivider() }
                    SettingsLinkRow { nav.open(.space, space: space.id) } label: {
                        if let icon = SpaceMenuIcon.image(for: space, size: 15) { Image(nsImage: icon).frame(width: 22, height: 22) }
                        SettingsWords(title: SpaceMenuTitle.plain(space.title).title)
                        Spacer(minLength: 8)
                        Text(store.profileName(space.profileID)).textLine(13, 18).foregroundStyle(Color.settingsFaint).lineLimit(1)
                    }
                    .accessibilityLabel(space.title)
                }
            }
            SettingsFootnote("Right-click a space in the sidebar to rename it, or change its icon or color.")
        }
    }
}

/// One space's page: what its pages open with, and turning it into a folder of another space.
struct SpaceDetailPane: View {
    let nav: SettingsNavigation
    @Environment(SidebarStore.self) private var store

    var body: some View {
        if let space = nav.space.flatMap(store.space) {
            detail(space).id("\(space.id)-\(nav.shown)")  // the engines are read again each time Settings comes up
        }
    }

    private func detail(_ space: Space) -> some View {
        let id = space.id
        let profiles: [(String, UUID?)] = ([nil] + store.profiles.map { Optional($0.id) }).map { (store.profileName($0), $0) }
        let profile = Binding<UUID?>(get: { space.profileID }, set: { store.setProfile($0, forSpace: id) })
        let others = store.orderedSpaces.filter { $0.id != id }
        return VStack(alignment: .leading, spacing: 0) {
            SettingsCard {
                SettingsCardRow { SettingsRowName("Profile") } trailing: {
                    SettingsMenuPicker("Profile", options: profiles, selection: profile)
                }
                SettingsCardDivider()
                SettingsCardRow { SettingsRowName("Search engine") } trailing: { engines(space) }
                if offersContainers(space) {
                    SettingsCardDivider()
                    SettingsCardRow {
                        SettingsRowName("Default container", detail: "New tabs in this space open in it.")
                    } trailing: { containers(space) }
                }
            }
            SettingsHeader("Folders").padding(.top, SettingsMetrics.sectionGap)
            SettingsCard {
                SettingsCardRow {
                    SettingsRowName("Turn into a folder", detail: "Its tabs move to a folder in another space, and this space goes.")
                } trailing: {
                    MenuButton {
                        let menu = NSMenu()
                        menu.autoenablesItems = false
                        for other in others {
                            MenuItems.add(menu, space: other) {
                                nav.open(.spaces)
                                store.exportSpace(id, intoFolderIn: other.id)
                            }
                        }
                        return menu
                    } label: { Text("Move to") }
                        .disabled(others.isEmpty)
                }
            }
        }
    }

    /// The engine the command bar searches with in this space (bug-306); Default follows the profile's.
    private func engines(_ space: Space) -> some View {
        let path = store.profilePath(space: space.id)
        let fallback = SearchEngines.shared.defaultEngine(profilePath: path, legacy: store.settings.searchEngine)
        let choices = ChromiumSearchEngine.spaceChoices(among: SearchEngines.shared.keywords(profilePath: path, custom: store.settings.customSearchEngines))
        let options: [(String, String?)] = [("Default (\(fallback.name))", nil)] + choices.map { ($0.name, $0.keyword.lowercased()) }
        let engine = Binding<String?>(get: { space.searchEngine?.lowercased() }, set: { picked in
            store.setSearchEngine(choices.first { $0.keyword.lowercased() == picked }?.keyword, forSpace: space.id)
        })
        return SettingsMenuPicker("Search engine", options: options, selection: engine, separatorBefore: options.dropFirst().first?.1)
    }

    private func offersContainers(_ space: Space) -> Bool {
        SpaceContainerRule.offers(spaceProfile: space.profileID, incognito: false, enabled: store.settings.tabContainersEnabled)
            && !store.containers(forSpace: space.id).isEmpty
    }

    /// The container new tabs in this space open in: ⌘T's, the command bar's, links from other apps (bug-1749).
    private func containers(_ space: Space) -> some View {
        let now = SpaceContainerRule.defaultContainer(space.defaultContainerID, spaceProfile: space.profileID, incognito: false, in: store.tabContainers)
        let options: [(String, UUID?)] = [("None", nil)] + store.containers(forSpace: space.id).map { ($0.name, Optional($0.id)) }
        return SettingsMenuPicker("Default container", options: options,
                                  selection: Binding(get: { now }, set: { store.setDefaultContainer($0, forSpace: space.id) }))
    }
}
