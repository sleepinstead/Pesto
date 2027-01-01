import Foundation

/// Exported password files: Firefox (url, username, password, …) and Safari
/// (Title, URL, Username, Password, Notes, OTPAuth). Columns are found by name.
public enum PasswordCSV {
    public struct Row: Equatable, Sendable {
        public let url, username, password: String

        public init(url: String, username: String, password: String) {
            self.url = url
            self.username = username
            self.password = password
        }
    }

    public static func rows(in text: String) -> [Row] {
        // A byte order mark, as Excel saves one, hid the first column's name (bug-2319).
        var rows = parse(text.unicodeScalars.first == "\u{FEFF}" ? String(text.unicodeScalars.dropFirst()) : text)
        guard !rows.isEmpty else { return [] }
        let header = rows.removeFirst().map { $0.lowercased().trimmingCharacters(in: .whitespaces) }
        guard let urlCol = header.firstIndex(where: { $0 == "url" || $0 == "origin" }),
              let userCol = header.firstIndex(where: { $0 == "username" || $0 == "login" }),
              let passCol = header.firstIndex(of: "password") else { return [] }
        return rows.compactMap { r in
            guard r.count > max(urlCol, userCol, passCol) else { return nil }
            return Row(url: r[urlCol], username: r[userCol], password: r[passCol])
        }
    }

    /// RFC 4180: quoted fields may hold commas, quotes ("") and newlines.
    private static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = ""
        var quoted = false
        var it = Array(text.unicodeScalars).makeIterator()
        var pending: Unicode.Scalar?
        while let c = pending ?? it.next() {
            pending = nil
            if quoted {
                if c == "\"" {
                    if let n = it.next() { if n == "\"" { field.unicodeScalars.append("\"") } else { quoted = false; pending = n } }
                    else { quoted = false }
                } else { field.unicodeScalars.append(c) }
            } else if c == "\"" { quoted = true }
            else if c == "," { row.append(field); field = "" }
            else if c == "\n" || c == "\r" {
                if c == "\r", let n = it.next(), n != "\n" { pending = n }
                row.append(field); field = ""
                if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
                row = []
            } else { field.unicodeScalars.append(c) }
        }
        row.append(field)
        if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
        return rows
    }
}
