/// The archived pages under the open tabs in the empty command bar: each page once.
public enum CommandBarRecents {
    /// Which of `archived` (addresses, newest first) to list, `limit` at most: not a page that is open, and only the
    /// newest copy of a page archived more than once.
    public static func archived(_ archived: some Sequence<String>, open: [String], limit: Int) -> [Int] {
        guard limit > 0 else { return [] }
        var listed = Set(open.map(TypedCompletion.key)), out: [Int] = []
        for (i, url) in archived.enumerated() where listed.insert(TypedCompletion.key(url)).inserted {
            out.append(i)
            if out.count == limit { break }
        }
        return out
    }
}
