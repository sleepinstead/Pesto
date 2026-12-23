import Foundation

/// Rules for the requests Pesto makes itself, outside the engine.
public enum NetworkRequests {
    /// A session that keeps nothing: no cookies (an ephemeral session still sends back the ones it was given, until
    /// Pesto quits), no cache and no sign-ins.
    public static func withoutTraces(timeout: TimeInterval, headers: [String: String] = [:]) -> URLSessionConfiguration {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        c.urlCache = nil
        c.urlCredentialStorage = nil
        c.timeoutIntervalForRequest = timeout
        c.httpAdditionalHeaders = headers
        return c
    }

    /// The bytes of a download, or nil as soon as there are more than `limit`: a server can send without end.
    public static func body<Bytes: AsyncSequence>(_ bytes: Bytes, limit: Int) async throws -> Data? where Bytes.Element == UInt8 {
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { return nil }
            data.append(byte)
        }
        return data
    }

    /// Whether what is typed in the command bar goes to the search engine for suggestions: never from an incognito
    /// window (as in Chrome), nor an address or a quick action.
    public static func suggests(for query: String, on: Bool, incognito: Bool, quickAction: Bool) -> Bool {
        on && !incognito && !quickAction && !query.isEmpty && !query.contains("://")
    }

    /// The engine's own user agent, with the version cut to its first number as Chromium does.
    public static func userAgent(chromium version: String) -> String {
        let major = version.prefix { $0.isNumber }
        return "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/\(major.isEmpty ? "159" : major).0.0.0 Safari/537.36"
    }
}
