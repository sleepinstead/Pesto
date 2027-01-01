import Foundation

/// A site offered on the welcome's "Pin your favorites". They are the same for everyone.
public struct StarterFavorite: Equatable, Sendable {
    public let name: String
    public let url: String
    /// Its file in resources/sites.
    public let logo: String
    /// Where it lives; its subdomains count too.
    let hosts: [String]

    public static let all = [
        StarterFavorite(name: "Gmail", url: "https://mail.google.com/", logo: "gmail", hosts: ["mail.google.com", "gmail.com"]),
        StarterFavorite(name: "YouTube", url: "https://www.youtube.com/", logo: "youtube", hosts: ["youtube.com"]),
        StarterFavorite(name: "Calendar", url: "https://calendar.google.com/", logo: "calendar", hosts: ["calendar.google.com"]),
        StarterFavorite(name: "Drive", url: "https://drive.google.com/", logo: "drive", hosts: ["drive.google.com"]),
        StarterFavorite(name: "Maps", url: "https://www.google.com/maps", logo: "maps", hosts: ["maps.google.com"]),
        StarterFavorite(name: "Notion", url: "https://www.notion.so/", logo: "notion", hosts: ["notion.so", "notion.com"]),
        StarterFavorite(name: "Slack", url: "https://app.slack.com/", logo: "slack", hosts: ["slack.com"]),
        StarterFavorite(name: "Figma", url: "https://www.figma.com/", logo: "figma", hosts: ["figma.com"]),
    ]

    public func holds(host: String) -> Bool { hosts.contains { host == $0 || host.hasSuffix("." + $0) } }

    /// Those ticked from the start, by logo: the first few that are among the visited sites, most visited first.
    public static func ticked(visited: [String], most: Int = 4) -> Set<String> {
        var logos: [String] = []
        for host in visited { if let site = all.first(where: { $0.holds(host: host) }), !logos.contains(site.logo) { logos.append(site.logo) } }
        return Set(logos.prefix(most))
    }
}
