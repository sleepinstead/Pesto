import SwiftUI

/// Tabs ▸ Containers (bug-1535): each container's colour and name, Remove, and Add Container. Not Arc's:
/// Firefox's and Ardia's tab containers, on from the start with Firefox's four (14 Dec 2026), one list for every
/// profile, so a page of its own beside the other tab settings, as Firefox keeps them, not inside each profile's card.
/// A tab goes in one from its menu (Move to Container ▸); Clear Data… opens Chrome's Delete browsing data in a tab in that
/// container, which deletes its cookies and site data at once and keeps it; removing one puts its tabs back in their
/// space's profile and deletes its cookies and site data at the next launch. Each profile has its own (bug-2012), listed
/// under its name once there are profiles; a space lists its profile's.
struct ContainersPage: View {
    @Environment(SidebarStore.self) private var store
    let actions: SettingsActions

    var body: some View {
            // Default's, then each profile's under its name (bug-2012); with no profiles, one list as before.
            VStack(alignment: .leading, spacing: 0) {
                ForEach([nil] + store.profiles.map { Optional($0.id) }, id: \.self) { profileID in
                    if !store.profiles.isEmpty {
                        SettingsHeader(store.profileName(profileID)).padding(.top, profileID == nil ? 0 : SettingsMetrics.sectionGap)
                    }
                    card(profileID)
                }
            }
            .opacity(store.settings.tabContainersEnabled ? 1 : 0.45)
            .disabled(!store.settings.tabContainersEnabled)
    }

    private func card(_ profileID: UUID?) -> some View {
        let list = SpaceContainerRule.containers(forProfile: profileID, in: store.tabContainers)
        return SettingsCard {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, c in
                if i > 0 { SettingsCardDivider() }
                row(c)
            }
            if !list.isEmpty { SettingsCardDivider() }
            SettingsCardRow {
                Button("Add Container") {
                    let used = Set(list.map(\.color))
                    store.addContainer(name: "Container \(list.count + 1)",
                                       color: TabContainer.Color.allCases.first { !used.contains($0) } ?? .blue, profileID: profileID)
                }
                .accessibilityLabel("Add Container to \(store.profileName(profileID))")
            } trailing: { EmptyView() }
        }
    }

    private func row(_ c: TabContainer) -> some View {
        SettingsCardRow {
            HStack(spacing: 8) {
                Menu {
                    ForEach(TabContainer.Color.allCases, id: \.self) { color in
                        Button { var e = c; e.color = color; store.updateContainer(e) } label: {
                            Label { Text(color.title) } icon: { Image(nsImage: SidebarMenus.containerDot(color)) }
                        }
                    }
                } label: {
                    // An image, not a SwiftUI shape: a borderless menu on macOS draws no shape as its label.
                    Image(nsImage: SidebarMenus.containerDot(c.color, size: 14))
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help("Colour")
                TextField("Name", text: Binding(get: { c.name }, set: { var e = c; e.name = $0; store.updateContainer(e) }))
                    .textFieldStyle(.plain).font(.system(size: 13, weight: .medium))
            }
        } trailing: {
            HStack(spacing: 8) {
                Button("Clear Data…") { actions.clearContainerData(c.id) }
                    .help("Choose what to delete from this container, such as its cookies and cached files. The container and its tabs stay.")
                Button("Remove") { store.removeContainer(c.id) }
                    .help("Its tabs go back to their space’s profile; its cookies and site data are deleted.")
            }
        }
    }
}
