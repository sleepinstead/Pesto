import PestoEngine
import SwiftUI

/// Settings ▸ Links ▸ Websites…: the sites each profile let open a kind of link (Gmail for email links, bug-1103),
/// with a way to remove one. Not in Arc; Chrome lists them at chrome://settings/handlers. A site gets here by asking
/// on its card (navigator.registerProtocolHandler) and Allow; a turned-down one is listed too, so it can ask again.
struct LinkHandlersView: View {
    @Environment(SidebarStore.self) private var store
    let close: () -> Void
    @State private var groups: [Group] = []

    /// Posted to put the sheet up over Settings ▸ Links.
    static let show = Notification.Name("PestoShowLinkHandlers")

    struct Group: Identifiable {
        let id: String
        let name: String
        let profilePath: String?
        let sites: [LinkHandlerSites.Site]
    }

    var body: some View {
        SettingsSheetFrame("Websites that open links", about: "Sites you let open email and other links, instead of an app on your Mac.", close: close) {
            VStack(spacing: 0) {
                SettingsSheetList(isEmpty: groups.isEmpty, empty: "When a website like Gmail asks to open email links and you allow it, it’s listed here.") {
                    ForEach(groups) { group in
                        if group.id != groups.first?.id { SettingsCardDivider() }
                        if groups.count > 1 {
                            SettingsMessage(text: group.name).frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, SettingsMetrics.cardRowInset).padding(.top, 12).padding(.bottom, 4)
                        }
                        ForEach(group.sites) { site in
                            if site.id != group.sites.first?.id { SettingsCardDivider() }
                            row(site, in: group)
                        }
                    }
                }
                SettingsSheetNote("A site asks when you visit it, as Gmail does for email links. Allowing it also makes Pesto your Mac’s app for those links. The same list is at chrome://settings/handlers.")
            }
        }
        .onAppear(perform: reload)
    }

    private func row(_ site: LinkHandlerSites.Site, in group: Group) -> some View {
        SettingsCardRow {
            SettingsIcon(Self.symbol(for: site.scheme), site.blocked ? .gray : .blue)
            SettingsWords(title: site.host, detail: site.detail)
        } trailing: {
            SettingsIconButton("minus.circle", "Remove \(site.host)") { remove(site, in: group) }
                .help(site.blocked ? "Let it ask again" : "Stop it opening these links")
        }
    }

    private static func symbol(for scheme: String) -> String {
        switch scheme {
        case "mailto": return "envelope.fill"
        case "webcal": return "calendar"
        case "tel", "callto": return "phone.fill"
        case "sms", "smsto", "mms": return "message.fill"
        default: return "link"
        }
    }

    private func reload() { groups = Self.groups(store: store) }

    private func remove(_ site: LinkHandlerSites.Site, in group: Group) {
        _ = LinkHandlersView.remove(site, profilePath: group.profilePath)
        reload()
    }

    /// Every profile's sites, Default first. Empty on an engine without the list (before bug-1103).
    static func groups(store: SidebarStore) -> [Group] {
        guard PestoEngineRuntime.responds(to: NSSelectorFromString("linkHandlersForProfile:")) else { return [] }
        let profiles: [(UUID?, String?)] = [(nil, nil)] + store.profiles.map { ($0.id, ExtensionStore.profilePath($0.directoryName)) }
        return profiles.compactMap { id, path in
            let sites = LinkHandlerSites.ordered(PestoEngineRuntime.linkHandlers(forProfile: path).compactMap(LinkHandlerSites.Site.init(row:)))
            guard !sites.isEmpty else { return nil }
            let name = ProfileNames.name(of: id, profiles: store.profiles, defaultProfileName: store.defaultProfileName)
            return Group(id: path ?? "Default", name: name, profilePath: path, sites: sites)
        }
    }

    static func remove(_ site: LinkHandlerSites.Site, profilePath: String?) -> Bool {
        guard PestoEngineRuntime.responds(to: NSSelectorFromString("removeLinkHandler:url:blocked:profilePath:")) else { return false }
        let removed = PestoEngineRuntime.removeLinkHandler(site.scheme, url: site.url, blocked: site.blocked, profilePath: profilePath)
        PestoLog.note("link handlers: \(removed ? "removed" : "couldn't remove") \(site.host) for \(site.scheme):\(site.blocked ? " (turned down)" : "")")
        return removed
    }
}
