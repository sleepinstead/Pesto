import PestoCore
import Testing

struct TypedURLTests {
    @Test(.bug(id: "bug-1191"), arguments: [
        ("example.com:8443", "https://example.com:8443"),
        ("localtest.me:8765/path", "https://localtest.me:8765/path"),
        ("router.local:8080", "https://router.local:8080"),
        ("example.com:8443?q=1", "https://example.com:8443?q=1"),
        ("localhost:3000", "http://localhost:3000"),
        ("192.168.1.1:8080", "http://192.168.1.1:8080"),
        ("mailto:a@b.c", "mailto:a@b.c"),
        ("tel:123", "tel:123"),
        ("javascript:alert(1)", "javascript:alert(1)"),
        ("about:blank", "about:blank"),
        ("data:text/html,hi", "data:text/html,hi"),
        ("pesto://settings", "chrome://settings"),
    ])
    func dottedHostsWithPortsOpenOverHTTPS(input: String, url: String) {
        #expect(TypedURL.fromInput(input) == url)
    }

    @Test(.bug(id: "bug-900"))
    func homePathsExpandAndOtherTextKeepsItsRule() {
        #expect(TypedURL.fromInput("~/Desktop/a b.html", home: "/Users/me") == "file:///Users/me/Desktop/a%20b.html")
        #expect(TypedURL.fromInput("~", home: "/Users/me") == "file:///Users/me")
        for input in ["~foo", "~ 50", "pesto browser"] {
            #expect(!TypedURL.looksLikeURL(input))
        }
        for input in ["/Users/me/a.html", "/"] {
            #expect(!TypedURL.looksLikeURL(input, filePaths: false))
        }
    }

    @Test(.bug(id: "bug-900"))
    func filePathsAreAddresses() {
        for input in ["/Users/me/notes/README.html", "/Users/me/My Notes/a b.html", "~/Desktop/a.html", "~", "/", "/r/swift"] {
            #expect(TypedURL.looksLikeURL(input))
        }
        for (input, expected) in [
            ("/Users/me/notes/README.html", "file:///Users/me/notes/README.html"),
            ("  /Users/me/My Notes/a b.html  ", "file:///Users/me/My%20Notes/a%20b.html"),
            ("/", "file:///"),
            ("/r/swift", "file:///r/swift"),
            ("/tmp/a#1?x=%20.html", "file:///tmp/a%231%3Fx=%2520.html"),
            ("/Users/me/dir/", "file:///Users/me/dir/"),
        ] {
            #expect(TypedURL.fromInput(input, home: "/Users/me") == expected)
        }
        #expect(TypedURL.pinnedDestination("/tmp/a.html") == "file:///tmp/a.html")
        #expect(TypedURL.navigation(typed: "/Users/me/a b.html", rowURL: nil, rowIsForTyped: false) == "file:///Users/me/a%20b.html")
    }

    @Test(arguments: [
        ("example.org/new?q=1", "https://example.org/new?q=1" as String?),
        ("  https://Example.com/a#b  ", "https://Example.com/a#b"),
        ("localhost:3000", "http://localhost:3000"),
        ("192.168.1.1/admin", "http://192.168.1.1/admin"),
        ("file:///tmp/a.html", "file:///tmp/a.html"),
        ("about:blank", "about:blank"),
        ("", nil),
        ("hello world", nil),
        ("notes", nil),
        ("javascript:alert(1)", nil),
        ("https://", nil),
        ("http:///path", nil),
    ])
    func pinnedDestination(input: String, url: String?) {
        #expect(TypedURL.pinnedDestination(input) == url)
    }

    @Test(.bug(id: "bug-512"))
    func textTypedPastAGoToRowIsSearchedUnlessItIsAnAddress() {
        // Still the row's text: the row's address.
        #expect(TypedURL.navigation(typed: "example.com", rowURL: "https://example.com/", rowIsForTyped: true) == "https://example.com/")
        // A comma typed before the rows caught up: not an address, so it is searched.
        #expect(TypedURL.navigation(typed: "example.com,", rowURL: "https://example.com/", rowIsForTyped: false) == nil)
        // More of an address typed past the row: that address.
        #expect(TypedURL.navigation(typed: "example.com/shop", rowURL: "https://example.com/", rowIsForTyped: false) == "https://example.com/shop")
    }

    @Test(.bug(id: "bug-545"), arguments: [
        ("chapter-2.16", false),
        ("3.14", false),
        ("v2.5", false),
        ("example.com", true),
        ("sub.example.co.uk/path", true),
        ("example.com:8080/a", true),
        ("192.168.1.1", true),
        ("localhost:3000", true),
    ])
    func aTopLevelDomainHasALetter(input: String, isAddress: Bool) {
        #expect(TypedURL.looksLikeURL(input) == isAddress)
    }

    /// A capital letter or IPv6's brackets sent a local address to the search engine.
    @Test(.bug(id: "bug-2320"), arguments: [
        ("Localhost:3000", "http://Localhost:3000"),
        ("LOCALHOST/a", "http://LOCALHOST/a"),
        ("[::1]", "http://[::1]"),
        ("[::1]:3000/a?b", "http://[::1]:3000/a?b"),
        ("[fe80::1:2]:8080", "http://[fe80::1:2]:8080"),
    ])
    func localAddressesAreNotSearches(input: String, url: String) {
        #expect(TypedURL.looksLikeURL(input))
        #expect(TypedURL.fromInput(input) == url)
    }

    @Test(.bug(id: "bug-2320"), arguments: ["[draft]", "[a]", "[]", "[1]", "[::1", "[abc] notes"])
    func bracketsAloneAreASearch(input: String) {
        #expect(!TypedURL.looksLikeURL(input))
    }

    @Test func searchesAreNotAddresses() {
        #expect(!TypedURL.looksLikeURL("pesto browser"))
        #expect(TypedURL.looksLikeURL("view-source:https://example.com"))
        #expect(TypedURL.fromInput("example.com") == "https://example.com")
        #expect(TypedURL.fromInput("localhost:3000/a") == "http://localhost:3000/a")
        #expect(TypedURL.fromInput("http://localhost:3000") == "http://localhost:3000")
        #expect(TypedURL.fromInput("mailto:a@example.com") == "mailto:a@example.com")
    }

    @Test(.bug(id: "bug-1248"), arguments: [
        ("localhosting.com", "https://localhosting.com"),
        ("localhosting.com:3000", "https://localhosting.com:3000"),
        ("localhost.evil.example/login", "https://localhost.evil.example/login"),
        ("localhost", "http://localhost"),
        ("localhost:3000", "http://localhost:3000"),
        ("localhost/path", "http://localhost/path"),
        ("localhost:3000/path?q#f", "http://localhost:3000/path?q#f"),
        ("localhost?q=1", "http://localhost?q=1"),
        ("localhost.", "http://localhost."),
        ("localhost:", "http://localhost:"),
        ("pesto.localhost:18766", "https://pesto.localhost:18766"),
        ("app.localhost", "https://app.localhost"),
        ("127.0.0.1:8080", "http://127.0.0.1:8080"),
    ])
    func onlyLocalhostItselfOpensOverHTTP(input: String, url: String) {
        #expect(TypedURL.fromInput(input) == url)
    }

    @Test(.bug(id: "bug-1191"))
    func dottedHostsWithPortsReachTypedDestinations() {
        #expect(TypedURL.pinnedDestination("example.com:8443/admin") == "https://example.com:8443/admin")
        #expect(TypedURL.navigation(typed: "router.local:8080", rowURL: nil, rowIsForTyped: false) == "https://router.local:8080")
    }

    @Test(.bug(id: "bug-1191"))
    func dottedHostsWithPortsAndQueriesReachTypedDestinations() {
        for input in ["example.com:8443?q=1", "example.com:8443#frag", "router.local:8080?a=b#c"] {
            #expect(TypedURL.looksLikeURL(input))
        }
        #expect(TypedURL.navigation(typed: "example.com:8443?q=1", rowURL: nil, rowIsForTyped: false) == "https://example.com:8443?q=1")
        #expect(TypedURL.pinnedDestination("example.com:8443#frag") == "https://example.com:8443#frag")
        for input in ["example.com?q=1", "3.14:80?x", "example.com:8443?q=1 x", "example.com:?q", "pesto browser", "mailto:a@b.c", "tel:123"] {
            #expect(!TypedURL.looksLikeURL(input))
        }
        #expect(TypedURL.fromInput("mailto:a@b.c") == "mailto:a@b.c")
    }

    @Test(.bug(id: "bug-1248"))
    func localhostPrefixesReachTypedDestinations() {
        for input in ["localhost@evil.example", "localhost:3000@evil.example", "localhostfoo", "user@example.com"] {
            #expect(!TypedURL.looksLikeURL(input))
            #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == nil)
            #expect(TypedURL.pinnedDestination(input) == nil)
        }
        for input in ["localhost@evil.example", "user@example.com"] {
            #expect(TypedURL.fromInput(input) == "https://" + input)
        }
        for input in ["localhosting.com", "localhost.evil.example/login", "localhost", "localhost:3000/path?q#f"] {
            #expect(TypedURL.looksLikeURL(input))
        }
        #expect(TypedURL.pinnedDestination("localhost.evil.example/login") == "https://localhost.evil.example/login")
        #expect(TypedURL.navigation(typed: "localhosting.com", rowURL: nil, rowIsForTyped: false) == "https://localhosting.com")
    }

    @Test func aSiteWithoutHTTPSOpensOverHTTPOnlyWhenPestoChoseHTTPS() {
        #expect(TypedURL.choseHTTPS("Old.example/a"))
        #expect(TypedURL.choseHTTPS("old.example:8080"))
        for typed in ["https://old.example", "http://old.example", "localhost:3000", "127.0.0.1", "mailto:a@b.c"] { #expect(!TypedURL.choseHTTPS(typed)) }
        func fallback(_ url: String, _ code: Int, _ chosen: [String] = ["https://Old.example"], only: Bool = false) -> String? {
            TypedURL.insecureFallback(failed: url, errorCode: code, chosen: chosen, httpsOnly: only)
        }
        #expect(fallback("https://old.example/", -102) == "http://old.example/")
        #expect(fallback("https://old.example/", -107) == "http://old.example/")
        #expect(fallback("https://old.example/", -102, []) == nil, "typed with https, or a link")
        #expect(fallback("https://old.example/other", -102) == nil)
        #expect(fallback("https://old.example/", -102, only: true) == nil)
        for code in [-105, -106, -3, -200, -201, -202] { #expect(fallback("https://old.example/", code) == nil) }
        #expect(fallback("http://old.example/", -102) == nil)
    }
}
