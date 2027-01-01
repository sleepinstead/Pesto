import Foundation

/// The name of a folder that ⌘-clicked links make (`LinkGroupFolder`).
public enum LinkGroupNames {
    /// The site the links came from, so a ⌘-click on YouTube makes "YouTube", not Dia's "Group 1". Arc's own name for a site when it has one
    /// (Site Search's list: `mail.google.com` is "Gmail"), otherwise the address as people read it without `www.`
    /// (`nytimes.com`, `bbc.co.uk`, Unicode for a Punycode host as IDNDisplay allows). nil, so the group stays "Group N",
    /// for a page that isn't a site: not http(s), no host, an IP address, a one-word host (`localhost`, a printer), or a
    /// name reserved for tests and examples (RFC 2606, 6761: .example, .test, .invalid, .localhost).
    public static func siteName(url: String?) -> String? {
        guard let url, let u = URL(string: url), let scheme = u.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = u.host?.lowercased(), !host.isEmpty else { return nil }
        if host.hasSuffix(".") { host.removeLast() }
        if host.contains(":") || host.allSatisfy({ $0.isNumber || $0 == "." }) { return nil }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard labels.count >= 2, !labels.contains(where: \.isEmpty),
              !["example", "test", "invalid", "localhost"].contains(labels[labels.count - 1]),
              !(labels.count >= 2 && labels[labels.count - 2] == "example" && ["com", "net", "org"].contains(labels[labels.count - 1]))
        else { return nil }
        if let known = SiteSearch.all.filter({ host == $0.host || host.hasSuffix("." + $0.host) })
            .max(by: { $0.host.count < $1.host.count }) { return known.name }
        // The registrable part: the last two labels, three under a country's second level (co.uk, com.au, ne.jp).
        let secondLevel: Set<String> = ["co", "com", "org", "net", "ac", "gov", "edu", "ne", "or", "go", "gob", "nic"]
        let keep = labels.count >= 3 && labels[labels.count - 1].count == 2 && secondLevel.contains(labels[labels.count - 2]) ? 3 : 2
        return String(IDNDisplay.host(labels.suffix(keep).joined(separator: ".")).prefix(32))
    }

    /// A new link group's name: its source page's site (`siteName`), or Dia's "Group N" (`LinkGroupFolder.name`).
    public static func newGroupName(sourceURL: String?, otherwise groupN: String) -> String {
        siteName(url: sourceURL) ?? groupN
    }

}
