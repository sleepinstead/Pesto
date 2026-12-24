import Foundation
import PestoCore
import Testing

struct ProtectedMediaTests {
    private func answer(host: String = "https://dl.google.com/release2/", version: String = "4.10.3112.0", id: String = "oimompecagnajdejgnnjijobebaeigek",
                        hash: String = String(repeating: "aB", count: 32)) -> Data {
        Data((")]}'\n" + #"{"response":{"server":"prod","app":[{"appid":"\#(id)","updatecheck":{"status":"ok","urls":{"url":[{"codebase":"http://dl.google.com/release2/"},{"codebase":"\#(host)"}]},"manifest":{"version":"\#(version)","packages":{"package":[{"hash_sha256":"\#(hash)","size":20423379,"name":"module.crx3"}]}}}}]}}"#).utf8)
    }

    @Test func googlesAnswerNamesTheModule() throws {
        let package = try #require(ProtectedMedia.package(in: answer()))
        #expect(package.version == "4.10.3112.0")
        #expect(package.url.absoluteString == "https://dl.google.com/release2/module.crx3", "never over plain HTTP")
        #expect(package.sha256 == String(repeating: "ab", count: 32))
    }

    @Test func anythingElseIsRefused() {
        #expect(ProtectedMedia.package(in: answer(host: "https://example.com/")) == nil)
        #expect(ProtectedMedia.package(in: answer(host: "https://dl.google.com.example.com/")) == nil)
        #expect(ProtectedMedia.package(in: answer(version: "../../x")) == nil)
        #expect(ProtectedMedia.package(in: answer(id: "other")) == nil)
        #expect(ProtectedMedia.package(in: answer(hash: "ab")) == nil)
        #expect(ProtectedMedia.package(in: Data("<html>".utf8)) == nil)
    }

    @Test func theQuestionSaysNothingAboutThisMac() throws {
        let text = try #require(String(data: ProtectedMedia.question(chromium: "159.0.8154.113"), encoding: .utf8))
        #expect(text.contains("oimompecagnajdejgnnjijobebaeigek"))
        for word in ["requestid", "sessionid", "userid", "hw", "physmemory", "machine"] { #expect(!text.contains("\"\(word)\"")) }
    }

    @Test func theNewestVersionCounts() {
        #expect(ProtectedMedia.newest(in: ["4.10.999.0", ".DS_Store", "4.10.3112.0", "tmp"]) == "4.10.3112.0")
        #expect(ProtectedMedia.newest(in: [".DS_Store"]) == nil)
    }

    @Test func aNewerOneIsLookedForOnceAWeek() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        #expect(ProtectedMedia.isDue(last: nil, now: now))
        #expect(!ProtectedMedia.isDue(last: now.addingTimeInterval(-6 * 86400), now: now))
        #expect(ProtectedMedia.isDue(last: now.addingTimeInterval(-7 * 86400), now: now))
    }

    @Test func theSwitchShowsWhatTheRestartWillDo() {
        #expect(!ProtectedMedia.State.off.isOn && !ProtectedMedia.State.restart(on: false).isOn)
        #expect(ProtectedMedia.State.downloading(5).isOn && ProtectedMedia.State.restart(on: true).isOn && ProtectedMedia.State.on.isOn)
        #expect(ProtectedMedia.State.downloading(40).status == "Downloading… 40%")
        #expect(ProtectedMedia.State.on.status.isEmpty)
    }

    @Test func thePackagesZipStartsAfterItsHeader() {
        let head = Array("Cr24".utf8) + [3, 0, 0, 0]
        #expect(CrxPackage.archiveStart(header: head + [0x45, 0x02, 0, 0]) == 12 + 0x245)
        #expect(CrxPackage.archiveStart(header: head) == nil)
        #expect(CrxPackage.archiveStart(header: Array("Cr24".utf8) + [2, 0, 0, 0, 1, 0, 0, 0]) == nil)
    }
}
