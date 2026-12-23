import Foundation

/// One thing a Settings search can find (bug-1089): a row, a page, or something in a list. `SettingsCatalog`
/// lists them.
public struct SettingsEntry: Hashable, Sendable {
    public let page: SettingsPage
    /// The heading it is under ("" for none).
    public let section: String
    public let title: String
    public let detail: String
    /// A page itself or a thing in a list the window draws: picking it opens the page and lights nothing.
    public let listed: Bool

    public init(page: SettingsPage, section: String, title: String, detail: String, listed: Bool = false) {
        self.page = page
        self.section = section
        self.title = title
        self.detail = detail
        self.listed = listed
    }

    /// "Sidebar ▸ Folders": the section, the page a row in it opens, and the heading.
    public var trail: String {
        var parts = [page.section.title]
        if page.parent != nil, title != page.title { parts.append(page.title) }
        if !section.isEmpty { parts.append(section) }
        return parts.joined(separator: " ▸ ")
    }
}

/// Settings search (bug-1089, not in Arc: Arc's Settings has no search field). Every word typed has to
/// start a word somewhere in the entry (its title, detail, section or tab), so "dark" finds "Dark Mode" and
/// "Switch to Dark Mode" but "ark" finds neither; case and accents don't count. Titles rank above sections and
/// tabs, which rank above details; a title the whole query starts ranks first.
public enum SettingsSearch {
    public static func results(for query: String, in entries: [SettingsEntry] = SettingsCatalog.entries,
                               limit: Int = 60) -> [SettingsEntry] {
        let terms = words(query)
        guard !terms.isEmpty else { return [] }
        let phrase = terms.joined(separator: " ")
        var scored: [(entry: SettingsEntry, score: Int, order: Int)] = []
        for (order, e) in entries.enumerated() {
            let title = words(e.title), place = words(e.section + " " + e.page.title + " " + e.page.section.title), detail = words(e.detail)
            var score = 0
            var all = true
            for t in terms {
                if title.contains(where: { $0.hasPrefix(t) }) { score += 3 }
                else if place.contains(where: { $0.hasPrefix(t) }) { score += 2 }
                else if detail.contains(where: { $0.hasPrefix(t) }) { score += 1 }
                else { all = false; break }
            }
            guard all else { continue }
            let joinedTitle = title.joined(separator: " ")
            if joinedTitle.hasPrefix(phrase) { score += 6 } else if joinedTitle.contains(phrase) { score += 3 }
            scored.append((e, score, order))
        }
        var seen = Set<String>()
        return scored
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.order < $1.order }
            .map(\.entry)
            .filter { seen.insert($0.page.rawValue + "/" + $0.title).inserted }
            .prefix(limit)
            .map { $0 }
    }

    /// Lowercased, accent-free words: letters and digits, with ⌘ ⌥ ⇧ ⌃ kept as words of their own, each in American
    /// spelling as Settings writes it.
    static func words(_ s: String) -> [String] {
        let folded = s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        var out: [String] = []
        var word = ""
        for ch in folded {
            if ch.isLetter || ch.isNumber {
                word.append(ch)
            } else {
                if !word.isEmpty { out.append(american(word)); word = "" }
                if "⌘⌥⇧⌃".contains(ch) { out.append(String(ch)) }
            }
        }
        if !word.isEmpty { out.append(american(word)) }
        return out
    }

    /// British beginnings of words and the American ones Settings uses, so "favourites" finds Favorites (bug-1678).
    private static let britishStems: [(String, String)] = [
        ("favour", "favor"), ("colour", "color"), ("behaviour", "behavior"), ("honour", "honor"), ("grey", "gray"),
        ("customis", "customiz"), ("personalis", "personaliz"), ("organis", "organiz"), ("synchronis", "synchroniz"),
        ("optimis", "optimiz"), ("minimis", "minimiz"), ("maximis", "maximiz"), ("recognis", "recogniz"),
        ("prioritis", "prioritiz"), ("summaris", "summariz"), ("authoris", "authoriz"), ("dialogue", "dialog"),
    ]
    /// Whole British words whose American spelling isn't just a different beginning.
    private static let britishWords: [String: String] = [
        "centre": "center", "centred": "centered", "centres": "centers", "licence": "license", "licences": "licenses",
        "cancelled": "canceled", "cancelling": "canceling",
    ]

    static func american(_ word: String) -> String {
        if let whole = britishWords[word] { return whole }
        for (british, us) in britishStems where word.hasPrefix(british) { return us + word.dropFirst(british.count) }
        return word
    }
}
