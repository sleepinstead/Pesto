import HashCore
import Testing

struct EngineVersionTests {
    @Test func theEngineIsNamedByItsChromiumVersion() {
        #expect(EngineVersion.label(chromium: "158.0.8127.37") == "Chromium 158.0.8127.37")
    }
}

struct HashVersionTests {
    @Test(.bug(id: "bug-461"))
    func theCopiedVersionNamesBuildAndEngine() {
        #expect(HashVersion.line(short: "0.1.45", build: "202611161908", engine: "Chromium 158.0.8127.37")
            == "Hash 0.1.45 (202611161908) · Chromium 158.0.8127.37")
    }

    @Test func aMissingBuildOrEngineLeavesItOut() {
        #expect(HashVersion.line(short: "0.1.45", build: "", engine: "Chromium 158.0.8127.37") == "Hash 0.1.45 · Chromium 158.0.8127.37")
        #expect(HashVersion.line(short: "dev", build: "1", engine: "") == "Hash dev (1)")
    }
}
