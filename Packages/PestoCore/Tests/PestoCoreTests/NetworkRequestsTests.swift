import Foundation
import PestoCore
import Testing

struct NetworkRequestsTests {
    @Test func aSessionKeepsNoCookiesCacheOrSignIns() {
        let c = NetworkRequests.withoutTraces(timeout: 3, headers: ["Accept": "text/plain"])
        #expect(c.httpCookieStorage == nil && c.urlCache == nil && c.urlCredentialStorage == nil)
        #expect(!c.httpShouldSetCookies && c.httpCookieAcceptPolicy == .never)
        #expect(c.timeoutIntervalForRequest == 3)
        #expect(c.httpAdditionalHeaders as? [String: String] == ["Accept": "text/plain"])
    }

    private func bytes(_ count: Int) -> AsyncStream<UInt8> {
        AsyncStream { c in
            for i in 0..<count { c.yield(UInt8(i % 256)) }
            c.finish()
        }
    }

    @Test func aBodyUpToTheLimitIsReadWhole() async throws {
        #expect(try await NetworkRequests.body(bytes(0), limit: 4) == Data())
        #expect(try await NetworkRequests.body(bytes(4), limit: 4) == Data([0, 1, 2, 3]))
        #expect(try await NetworkRequests.body(bytes(5), limit: 4) == nil)
    }

    @Test func aBodyWithoutEndStopsAtTheLimit() async throws {
        let endless = AsyncStream<UInt8> { 1 }
        #expect(try await NetworkRequests.body(endless, limit: 1000) == nil)
    }

    @Test func nothingTypedInIncognitoGoesToTheSearchEngine() {
        #expect(NetworkRequests.suggests(for: "tea", on: true, incognito: false, quickAction: false))
        #expect(!NetworkRequests.suggests(for: "tea", on: true, incognito: true, quickAction: false))
        #expect(!NetworkRequests.suggests(for: "tea", on: false, incognito: false, quickAction: false))
        #expect(!NetworkRequests.suggests(for: "tea", on: true, incognito: false, quickAction: true))
        #expect(!NetworkRequests.suggests(for: "https://example.com", on: true, incognito: false, quickAction: false))
        #expect(!NetworkRequests.suggests(for: "", on: true, incognito: false, quickAction: false))
    }

    @Test func theUserAgentFollowsTheEngine() {
        #expect(NetworkRequests.userAgent(chromium: "160.0.1.2").contains(" Chrome/160.0.0.0 "))
        #expect(NetworkRequests.userAgent(chromium: "").contains(" Chrome/159.0.0.0 "))
    }
}
