import Foundation

public enum HTMLEntities {
    /// The five characters HTML and XML escape, `&amp;` last: "&amp;lt;" says "&lt;", not "<" (bug-2321).
    public static func decoded(_ s: String) -> String {
        [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&")].reduce(s) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }
}
