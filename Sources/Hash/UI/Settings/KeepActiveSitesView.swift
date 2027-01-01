import SwiftUI

/// Settings ▸ Tabs ▸ Memory ▸ "Always keep these sites active" (bug-458): Arc's list at
/// arc://settings/performance, drawn as Air Traffic Control's sheet is. Chrome's dialog adds a typed
/// address or a site from "Currently open sites"; here Add Site's menu offers both. Each row is the
/// address, whether its subdomains count, and a remove button. The same sheet edits Dark websites' sites kept
/// light (bug-1452), given its list and its words.
struct KeepActiveSitesView: View {
    /// What the sheet says: its title and subtitle, what an empty list shows and the note under the list.
    struct Copy {
        var title: String
        var subtitle: String
        var empty: String
        var footnote: String

        static let keepActive = Copy(
            title: "Always keep these sites active",
            subtitle: "Their tabs stay in memory and keep running while hidden.",
            empty: "Tabs on the sites you add here are never put to sleep or frozen, however long they stay hidden.",
            footnote: "“example.com” with its subdomains also covers app.example.com, never notexample.com. The same list is at chrome://settings/performance.")
        static let keptLight = Copy(
            title: "Sites kept light",
            subtitle: "Dark websites leaves their pages as the site draws them.",
            empty: "Pages on the sites you add here are never drawn dark. The Site Control Center’s Dark Website switch adds and removes the site you’re on.",
            footnote: "“example.com” with its subdomains also covers app.example.com, never notexample.com.")
    }

    @Environment(SidebarStore.self) private var store
    var list: WritableKeyPath<AppSettings, [KeepActiveSite]> = \.keepActiveSites
    var copy = Copy.keepActive
    let close: () -> Void
    @FocusState private var focusedSite: UUID?

    var body: some View {
        let sites = store.settings[keyPath: list]
        SettingsSheetFrame(copy.title, about: copy.subtitle, close: close) {
            addMenu
        } content: {
            VStack(spacing: 0) {
                SettingsSheetList(isEmpty: sites.isEmpty, empty: copy.empty, newest: sites.last?.id) {
                    ForEach(sites) { site in
                        VStack(spacing: 0) {
                            if site.id != sites.first?.id { SettingsCardDivider() }
                            siteRow(site.id)
                        }
                        .id(site.id)
                    }
                }
                SettingsSheetNote(copy.footnote)
            }
        }
        .onAppear { DispatchQueue.main.async { NSApp.keyWindow?.makeFirstResponder(nil) } }
        .onDisappear { store.settings[keyPath: list] = KeepActiveSite.tidied(store.settings[keyPath: list]) }
    }

    /// Chrome's two ways in: an address typed into a new row, or a site a tab has open now.
    private var addMenu: some View {
        let open = openSites
        let items = [SettingsPopup.Item(title: "Type an Address", isOn: false)]
            + open.enumerated().map { i, host in .init(title: host, starts: i == 0, heading: i == 0 ? "Currently Open Sites" : nil, isOn: false) }
        return SettingsMenuPicker(label: "Add Site", items: items, selection: 0, value: "Add Site") { addSite($0 == 0 ? "" : open[$0 - 1]) }.fixedSize()
    }

    private func siteRow(_ id: UUID) -> some View {
        SettingsCardRow {
            SettingsField(placeholder: "example.com", text: binding(id, \.host))
                .focused($focusedSite, equals: id)
                .accessibilityLabel("Address")
        } trailing: {
            SettingsMenuPicker("Scope", options: [("and its subdomains", true), ("this address only", false)], selection: binding(id, \.includesSubdomains))
            SettingsIconButton("minus.circle", "Remove") { removeSite(id) }
        }
    }

    /// Hosts of the open tabs that no entry covers yet, most tabs first. Incognito tabs aren't offered.
    private var openSites: [String] {
        var counts: [String: Int] = [:]
        for item in store.allTabs() where !store.isIncognito(item: item.id) {
            // www. dropped: example.com with its subdomains covers www.example.com and the rest.
            guard let url = item.tab?.url, url.hasPrefix("http"), let host = AppSettings.siteKey(for: url),
                  !store.settings[keyPath: list].contains(where: { $0.matches(url: url) }) else { continue }
            counts[host, default: 0] += 1
        }
        return counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(20).map(\.key)
    }

    private func binding<T>(_ id: UUID, _ key: WritableKeyPath<KeepActiveSite, T>) -> Binding<T> {
        Binding(
            get: { store.settings[keyPath: list].first { $0.id == id }.map { $0[keyPath: key] } ?? KeepActiveSite(host: "")[keyPath: key] },
            set: { value in
                guard let i = store.settings[keyPath: list].firstIndex(where: { $0.id == id }) else { return }
                var sites = store.settings[keyPath: list]
                sites[i][keyPath: key] = value
                store.settings[keyPath: list] = sites
            })
    }

    private func addSite(_ host: String) {
        let site = KeepActiveSite(host: host)
        store.settings[keyPath: list].append(site)
        if host.isEmpty { focusedSite = site.id }
    }

    private func removeSite(_ id: UUID) {
        if focusedSite == id { focusedSite = nil }
        store.settings[keyPath: list].removeAll { $0.id == id }
    }
}
