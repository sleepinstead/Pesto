enum PopupPattern {
    /// The separator `^` stands for: anything but a letter, a digit or `_ - . %` (the end of the address too).
    private static let separator = "[^a-zA-Z0-9_.%-]"

    /// An Adblock Plus address pattern (`||`, `|`, `*`, `^`) as a regular expression that
    /// has no alternation and anchors only at its ends. Nil for one it can't take.
    static func regex(_ pattern: String) -> String? {
        var body = Substring(pattern)
        var out = ""
        if body.hasPrefix("||") {
            out = "^[^:]+://+([^:/]+\\.)?"
            body = body.dropFirst(2)
        } else if body.hasPrefix("|") {
            out = "^"
            body = body.dropFirst()
        }
        var anchoredEnd = false
        if body.hasSuffix("|") {
            anchoredEnd = true
            body = body.dropLast()
        }
        // A leading or trailing wildcard says nothing for an unanchored match.
        if out.isEmpty { while body.first == "*" { body = body.dropFirst() } }
        if !anchoredEnd { while body.last == "*" { body = body.dropLast() } }
        for (i, ch) in zip(body.indices, body) {
            switch ch {
            case "*": out += ".*"
            case "^":
                let last = body.index(after: i) == body.endIndex
                out += last ? (anchoredEnd ? separator + "?" : "(" + separator + ".*)?$") : separator
                if last && !anchoredEnd { return out }
            default: out += escape(String(ch))
            }
        }
        if anchoredEnd { out += "$" }
        guard !out.isEmpty, out.allSatisfy(\.isASCII) else { return out.isEmpty ? ".*" : nil }
        return out
    }

    private static func escape(_ text: String) -> String {
        var out = ""
        for ch in text {
            if "\\.+?()[]{}$|^*".contains(ch) { out.append("\\") }
            out.append(ch)
        }
        return out
    }
}
