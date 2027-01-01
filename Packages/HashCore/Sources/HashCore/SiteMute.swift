/// Mute Site (Chrome's and Dia's): every tab on a muted site is silent, those opened later too.
extension AppSettings {
    /// The address of a page with sound a site can be muted by: a web page's.
    public static func canMuteSite(url: String) -> Bool { (url.hasPrefix("https://") || url.hasPrefix("http://")) && siteKey(for: url)?.isEmpty == false }

    public func isSiteMuted(url: String) -> Bool {
        guard !mutedSites.isEmpty, Self.canMuteSite(url: url), let site = Self.siteKey(for: url) else { return false }
        return mutedSites.contains(site)
    }

    public mutating func setSiteMuted(_ muted: Bool, url: String) {
        guard Self.canMuteSite(url: url), let site = Self.siteKey(for: url) else { return }
        mutedSites.removeAll { $0 == site }
        if muted { mutedSites.append(site) }
    }

    /// Whether a tab is silent: muted itself, or on a muted site.
    public func isMuted(_ tab: TabData) -> Bool { tab.muted || isSiteMuted(url: tab.url) }
}
