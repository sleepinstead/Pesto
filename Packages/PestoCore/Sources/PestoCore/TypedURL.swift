import Foundation

/// What typed text means as an address: the command bar's rule for telling a URL from a search,
/// and the scheme it gets when it has none.
public enum TypedURL {
    /// Chrome's url_fixer treats absolute and home paths as file addresses (bug-900).
    private static func isFilePath(_ t: String) -> Bool {
        t.hasPrefix("/") || t == "~" || t.hasPrefix("~/")
    }

    /// localhost in any case, or an IPv6 address in its brackets (bug-2320).
    private static func isLocalhost(_ t: String) -> Bool {
        t.range(of: #"^(?i:localhost\.?|\[(?=[^\]]*:[^\]]*:)[0-9a-f:.]+\])(:\d*)?([/?#].*)?$"#, options: .regularExpression) != nil
    }

    public static func looksLikeURL(_ s: String, filePaths: Bool = true) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        if filePaths && isFilePath(t) { return true }
        if t.isEmpty || t.contains(" ") { return false }
        if t.range(of: #"^[a-zA-Z][a-zA-Z0-9+.\-]*://"#, options: .regularExpression) != nil { return true }
        if isLocalhost(t) || t.hasPrefix("about:") || t.hasPrefix("view-source:") || t.hasPrefix("data:") || t.hasPrefix("file:") { return true }
        if t.range(of: #"^(\d{1,3}\.){3}\d{1,3}(:\d+)?(/.*)?$"#, options: .regularExpression) != nil { return true }
        // host.tld[:port][/path|?query|#frag] (query and fragment require a port)
        guard t.range(of: #"^[\w\-]+(\.[\w\-]+)+(:\d+([/?#]\S*)?|/\S*)?$"#, options: .regularExpression) != nil else { return false }
        // A top-level domain is never all digits: "3.14" or "chapter-2.16" is a search, as in Chrome (bug-545).
        // IPv4 addresses matched above.
        let host = t.prefix { $0 != "/" && $0 != ":" }
        let tld = host.split(separator: ".").last ?? ""
        return tld.contains { $0.isLetter }
    }

    public static func fromInput(_ s: String, home: String = NSHomeDirectory()) -> String {
        // pesto://settings is Chromium's chrome://settings, as Arc's arc:// is (bug-944).
        let t = ChromePageAddress.typed(s.trimmingCharacters(in: .whitespaces))
        if isFilePath(t) {
            let path = t.hasPrefix("~") ? home + t.dropFirst() : t
            return URL(fileURLWithPath: path, isDirectory: path.hasSuffix("/")).absoluteString
        }
        if t.range(of: #"^[a-zA-Z][a-zA-Z0-9+.\-]*://"#, options: .regularExpression) != nil { return t }
        // Before the bare-scheme check: "localhost:3000" is a host and port, not a "localhost:" URL.
        if isLocalhost(t) || t.range(of: #"^(\d{1,3}\.){3}\d{1,3}"#, options: .regularExpression) != nil {
            return "http://" + t
        }
        // Before the bare-scheme check: a dotted host and port opens over HTTPS (bug-1191).
        if t.range(of: #"^[\w\-]+(\.[\w\-]+)+:\d+([/?#].*)?$"#, options: .regularExpression) != nil {
            return "https://" + t
        }
        if t.range(of: #"^[a-zA-Z][a-zA-Z0-9+.\-]*:"#, options: .regularExpression) != nil { return t }
        return "https://" + t
    }

    /// Whether `fromInput` chose https for `s` itself: a site typed without a scheme.
    public static func choseHTTPS(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        return !t.contains("://") && fromInput(t) == "https://" + t
    }

    /// The http address to try when a site Pesto chose https for has no https at all, as Chrome does: `chosen` are the
    /// addresses it chose https for. nil for any other failure (no network, no such site, a bad certificate, which is a
    /// warning to heed), for an address the person typed https for, and with Settings ▸ Privacy ▸ Always use secure connections.
    public static func insecureFallback(failed url: String, errorCode: Int, chosen: [String], httpsOnly: Bool) -> String? {
        // Closed, reset, refused, no TLS spoken, timed out, nothing sent.
        guard !httpsOnly, [-100, -101, -102, -107, -118, -324].contains(errorCode), url.hasPrefix("https://") else { return nil }
        func bare(_ s: String) -> String { s.hasSuffix("/") ? String(s.dropLast()) : s }
        guard chosen.contains(where: { bare($0).lowercased() == bare(url).lowercased() }) else { return nil }
        return "http://" + url.dropFirst("https://".count)
    }

    /// The page a command bar "go to" row opens on Return. While the typed text is still what the
    /// row was made for, the row's own address. Text typed past it before the rows caught up (a comma
    /// after "example.com") opens only if it is an address itself; nil means search it (bug-512).
    public static func navigation(typed: String, rowURL: String?, rowIsForTyped: Bool) -> String? {
        // A history row from Arc keeps its arc:// address: it opens the Chromium page too (bug-1768).
        if rowIsForTyped { return rowURL.map(ChromePageAddress.typed) ?? fromInput(typed) }
        return looksLikeURL(typed) ? fromInput(typed) : nil
    }

    /// Arc's Edit Pinned URL dialog: the address a pinned tab or favorite gets from the typed text,
    /// or nil when it isn't one (a search, a script, a web address without a host).
    public static func pinnedDestination(_ s: String) -> String? {
        let input = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard looksLikeURL(input) else { return nil }
        let url = fromInput(input)
        guard let parsed = URL(string: url) else { return nil }
        if ["http", "https"].contains(parsed.scheme?.lowercased() ?? ""), parsed.host?.isEmpty != false { return nil }
        return url
    }
}

/// The last addresses typed without a scheme, which got https (TypedURL.insecureFallback). In memory only.
@MainActor
public enum ChosenHTTPS {
    public static var recent: [String] = []

    public static func typed(_ text: String, became url: String) {
        guard TypedURL.choseHTTPS(text), recent.last != url else { return }
        recent = recent.suffix(7) + [url]
    }
}
