import PestoCore
import Testing

struct EngineVersionTests {
    @Test func theEngineIsNamedByItsChromiumVersion() {
        #expect(EngineVersion.label(chromium: "158.0.8127.37") == "Chromium 158.0.8127.37")
    }
}

struct PestoVersionTests {
    @Test(.bug(id: "bug-461"))
    func theCopiedVersionNamesBuildAndEngine() {
        #expect(PestoVersion.line(short: "0.1.45", build: "202611161908", engine: "Chromium 158.0.8127.37")
            == "Pesto 0.1.45 (202611161908) · Chromium 158.0.8127.37")
    }

    @Test func aMissingBuildOrEngineLeavesItOut() {
        #expect(PestoVersion.line(short: "0.1.45", build: "", engine: "Chromium 158.0.8127.37") == "Pesto 0.1.45 · Chromium 158.0.8127.37")
        #expect(PestoVersion.line(short: "dev", build: "1", engine: "") == "Pesto dev (1)")
    }
}
