import Foundation

/// How a line of a filter list in Adblock Plus / uBlock Origin syntax (EasyList's) is taken apart, for Pesto's
/// hiding rules, scriptlets and pop-up filters.
enum FilterList {
    /// "example.com##.ad" as its sites, marker and selector; nil for a line that isn't one. A
    /// hosts file's "## comment" and "#####" lines aren't: a selector never starts with a space,
    /// and "###" is an id only when a name follows.
    static func cosmetic(_ line: String) -> (domains: Substring, marker: String, selector: String)? {
        let markers = ["#@?#", "#@$#", "#@%#", "#?#", "#$#", "#%#", "#@#", "##"]
        var index = line.startIndex
        while let hash = line[index...].firstIndex(of: "#") {
            let rest = line[hash...]
            if let marker = markers.first(where: { rest.hasPrefix($0) }) {
                let selector = String(rest.dropFirst(marker.count))
                let domains = line[..<hash]
                if domains.contains(where: { $0 == " " || $0 == "/" }) { return nil }
                guard let first = selector.first, first != " ", first != "\t" else { return nil }
                if first == "#" {
                    guard let second = selector.dropFirst().first, second.isLetter || second == "_" || second == "-" else { return nil }
                }
                return (domains, marker, selector)
            }
            index = line.index(after: hash)
        }
        return nil
    }

    /// Selector syntax only uBlock or Adblock Plus run (procedural, scriptlets, HTML filters).
    static let extendedSyntax = [
        ":has-text(", ":-abp-", ":contains(", ":matches-css", ":xpath(", ":upward(", ":remove(", ":style(",
        ":watch-attr(", ":min-text-length(", ":matches-path(", ":matches-attr(", ":matches-prop(", ":matches-media(",
        ":others(", ":if(", ":if-not(", ":nth-ancestor(", ":remove-attr(", ":remove-class(", ":shadow(",
    ]

    /// "a.example,~b.example" or "a.example|~b.example": sites a rule is for and not for; nil when
    /// one of them isn't a plain host (uBlock's "example.*" sites, regexes).
    static func domains(_ text: Substring, separator: Character) -> (only: [String], unless: [String])? {
        var only: [String] = []
        var unless: [String] = []
        for entry in text.split(separator: separator) {
            let trimmed = entry.trimmingCharacters(in: .whitespaces)
            let negated = trimmed.hasPrefix("~")
            guard let domain = ParsedBlocklist.domain(Substring(negated ? String(trimmed.dropFirst()) : trimmed)) else { return nil }
            if negated { unless.append(domain) } else { only.append(domain) }
        }
        return (only, unless)
    }

    /// The site a host belongs to, near enough for first or third party: its last two labels, or
    /// three under a country's "co.", "com." and the like.
    static func site(_ host: String) -> String {
        let labels = host.split(separator: ".")
        guard labels.count > 2, let top = labels.last else { return host }
        let second = labels[labels.count - 2]
        let generic: Set<Substring> = ["co", "com", "net", "org", "gov", "edu", "ac", "ne", "or", "go"]
        return labels.suffix(top.count == 2 && generic.contains(second) ? 3 : 2).joined(separator: ".")
    }
}
