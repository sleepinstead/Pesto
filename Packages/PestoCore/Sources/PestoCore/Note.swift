import Foundation

/// A private note in a tab or a split pane (Dia 1.62's Notes): plain text that stays in the data folder
/// (`Notes/<id>.json`). Nothing reads it but this Mac.
public struct Note: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var text: String
    public var edited: Date

    public init(id: UUID = UUID(), text: String = "", edited: Date = Date()) {
        self.id = id
        self.text = text
        self.edited = edited
    }

    private enum CodingKeys: String, CodingKey { case id, text, edited }

    /// Only the id is needed: a file missing the rest still opens.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        edited = try c.decodeIfPresent(Date.self, forKey: .edited) ?? .distantPast
    }

    // MARK: Address

    public static let scheme = "note"
    /// The address its tab holds: `note://<id>`.
    public var url: String { "\(Self.scheme)://\(id.uuidString)" }
    public static func id(fromURL url: String) -> UUID? {
        guard url.hasPrefix("\(scheme)://") else { return nil }
        return UUID(uuidString: String(url.dropFirst(scheme.count + 3)))
    }

    // MARK: Title

    public static let untitled = "New Note"
    static let titleLimit = 80

    /// The tab's name: the first line with something on it.
    public var title: String { Self.title(of: text) }

    public static func title(of text: String) -> String {
        for line in text.split(whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if !line.isEmpty { return line.count > titleLimit ? line.prefix(titleLimit).trimmingCharacters(in: .whitespaces) + "…" : line }
        }
        return untitled
    }

    /// A note with nothing on it leaves no file behind.
    public var isBlank: Bool { text.allSatisfy(\.isWhitespace) }

    // MARK: Page

    /// The space left and right of the text, which stays a column in the middle however wide the page is.
    public static func sideMargin(pageWidth: Double, scale: Double) -> Double {
        max(32, ((pageWidth - 680 * max(1, scale)) / 2).rounded(.down))
    }

    // MARK: Find

    /// Where `query` is in `text` (UTF-16 ranges, as text views count), first to last.
    public static func matches(of query: String, in text: String, matchCase: Bool) -> [NSRange] {
        guard !query.isEmpty else { return [] }
        let whole = text as NSString
        let options: NSString.CompareOptions = matchCase ? [] : [.caseInsensitive, .diacriticInsensitive]
        var found: [NSRange] = [], from = 0
        while from < whole.length {
            let hit = whole.range(of: query, options: options, range: NSRange(location: from, length: whole.length - from))
            guard hit.location != NSNotFound, hit.length > 0 else { break }
            found.append(hit)
            from = hit.location + hit.length
        }
        return found
    }

    /// The match Find goes to from `current`, round the end; the first at or after `caret` with none yet.
    public static func nextMatch(from current: Int?, forward: Bool, among matches: [NSRange], caret: Int) -> Int? {
        guard !matches.isEmpty else { return nil }
        guard let current, matches.indices.contains(current) else { return matches.firstIndex { $0.location >= caret } ?? 0 }
        return (current + (forward ? 1 : matches.count - 1)) % matches.count
    }
}

/// The addresses of pages Pesto draws itself: they have no site, no favicon and no address to show.
public enum NativeAddress {
    public static func isNative(_ url: String) -> Bool { symbol(for: url) != nil }

    /// Whether the selected tab has an address to read (`tabURL` nil: no tab). A note's or an easel's is only its file's id:
    /// the sidebar's address field reads its placeholder, and a click opens a new tab's bar (bug-2268).
    public static func hasAddress(tabURL: String?) -> Bool { tabURL.map { !isNative($0) } ?? false }

    /// The SF Symbol where a site's tab shows its favicon.
    public static func symbol(for url: String) -> String? {
        if Note.id(fromURL: url) != nil { return "note.text" }
        return Easel.id(fromURL: url) != nil ? "pencil.and.scribble" : nil
    }

    /// The symbol as a tab's icon key (`TabData.iconKey`), so a split's row, a favorite and a drag draw it as they draw
    /// any tab's icon, light on a dark space. The favicon cache draws it (`symbol(iconKey:)`) and keeps no file for it.
    public static func iconKey(for url: String) -> String? { (symbol(for: url) ?? WelcomeTour.page(at: url)?.symbol).map { iconPrefix + $0 } }
    public static func symbol(iconKey: String) -> String? {
        iconKey.hasPrefix(iconPrefix) ? String(iconKey.dropFirst(iconPrefix.count)) : nil
    }
    private static let iconPrefix = TabCustomIcon.symbolPrefix + "page-"
}
