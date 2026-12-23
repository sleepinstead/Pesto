import Foundation
import Testing
@testable import PestoCore

struct AppVersionTests {
    @Test func releasesAreOrderedAsVersionsNotAsText() {
        let order = ["0.1.9", "0.1.10", "0.2.0-beta.2", "0.2.0-beta.10", "0.2.0-rc.1", "0.2.0", "0.2.0.1", "1.0"]
        let versions = order.compactMap(AppVersion.init)
        #expect(versions.count == order.count)
        #expect(versions.shuffled().sorted().map(\.description) == order)
    }

    @Test func aTagsVAndBuildAreLeftOut() {
        #expect(AppVersion("v0.2.0")?.description == "0.2.0")
        #expect(AppVersion("0.2.0+45") == AppVersion("0.2"))
    }

    @Test(arguments: ["", "v", "latest", "1..2", "1.x", "0.2.0-", "-1", "1.2.3.4.5"])
    func otherTagsAreNoVersion(_ tag: String) { #expect(AppVersion(tag) == nil) }
}

struct AppUpdateTests {
    private static let sum = String(repeating: "a1", count: 32)

    private func release(_ tag: String, draft: Bool = false, beta: Bool = false, zip: String? = nil, digest: String? = "sha256:\(sum)",
                         url: String? = nil, body: String = "") -> [String: Any] {
        ["tag_name": tag, "html_url": "https://github.com/sleepinstead/Pesto/releases/tag/\(tag)", "draft": draft, "prerelease": beta, "body": body,
         "assets": [["name": "SHA256SUMS.txt", "browser_download_url": "https://github.com/x", "digest": NSNull()],
                    ["name": zip ?? "Pesto-\(tag).zip", "browser_download_url": url ?? "https://github.com/sleepinstead/Pesto/releases/download/\(tag)/Pesto.zip",
                     "digest": digest ?? NSNull()] as [String: Any]]]
    }

    private func newest(_ releases: [[String: Any]], after: String = "0.1.0", betas: Bool = false) throws -> AppRelease? {
        try AppUpdate.newest(in: JSONSerialization.data(withJSONObject: releases), after: #require(AppVersion(after)), betas: betas)
    }

    @Test func theNewestReleaseIsFoundWhateverTheOrder() throws {
        let found = try #require(try newest([release("v0.1.5"), release("v0.2.0"), release("v0.1.10")]))
        #expect(found.version == AppVersion("0.2.0") && found.sha256 == Self.sum)
        #expect(found.download.absoluteString.hasSuffix("/v0.2.0/Pesto.zip"))
    }

    @Test func thisVersionAndOlderOnesAreNoUpdate() throws {
        #expect(try newest([release("v0.1.0"), release("v0.0.9")]) == nil)
        #expect(try newest([]) == nil)
    }

    /// The prebuilt engine has a release of its own in the same repository (docs/chromium-engine.md).
    @Test func theEnginesReleaseIsNoUpdate() throws {
        #expect(try newest([release("engine-159.0.8154.113", beta: true)], betas: true) == nil)
    }

    @Test func betasNeedTheirSetting() throws {
        let releases = [release("v0.2.0-beta.1"), release("v0.3.0", beta: true), release("v0.1.1")]
        #expect(try newest(releases)?.version == AppVersion("0.1.1"))
        #expect(try newest(releases, betas: true)?.version == AppVersion("0.3.0"))
    }

    /// Without GitHub's checksum the zip can't be checked, and a link elsewhere isn't the release's.
    @Test func aReleaseThatCannotBeCheckedIsPassedOver() throws {
        #expect(try newest([release("v0.2.0", draft: true)]) == nil)
        #expect(try newest([release("v0.2.0", digest: nil)]) == nil)
        #expect(try newest([release("v0.2.0", digest: "sha256:12")]) == nil)
        #expect(try newest([release("v0.2.0", digest: "md5:\(Self.sum)")]) == nil)
        #expect(try newest([release("v0.2.0", zip: "source.zip")]) == nil)
        #expect(try newest([release("v0.2.0", url: "https://example.com/Pesto.zip")]) == nil)
        #expect(try newest([release("v0.2.0", url: "http://github.com/Pesto.zip")]) == nil)
        #expect(try newest([release("nightly")]) == nil)
    }

    @Test func anAnswerThatIsNoListThrows() {
        #expect(throws: (any Error).self) {
            try AppUpdate.newest(in: Data(#"{"message":"API rate limit exceeded"}"#.utf8), after: AppVersion("0.1.0")!, betas: false)
        }
    }

    @Test func notesAreTheListWithoutItsMarkdown() {
        let body = "## What's new\r\n\r\nIntro.\r\n- **Faster** `tabs`\r\n* A [link](https://example.com) fixed\r\n"
        #expect(AppUpdate.notes(body) == ["Faster tabs", "A link fixed"])
        #expect(AppUpdate.notes("# 0.2\nOne line.\n\nAnother.") == ["One line.", "Another."])
        #expect(AppUpdate.notes("") == [])
    }

    @Test func theDialogShowsWhatFits() {
        let six = (1...6).map { "\($0)" }
        #expect(AppUpdate.shownNotes(six) == six)
        #expect(AppUpdate.shownNotes(six + ["7", "8"]) == ["1", "2", "3", "4", "5", "And 3 more changes"])
    }

    @Test func itLooksOnceADay() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(AppUpdate.isDue(last: nil, now: now))
        #expect(!AppUpdate.isDue(last: now.addingTimeInterval(-3600), now: now))
        #expect(AppUpdate.isDue(last: now.addingTimeInterval(-86_400), now: now))
        #expect(AppUpdate.isDue(last: now.addingTimeInterval(3600), now: now), "the clock was set back")
    }

    @Test func settingsStartWithChecksOnAndBetasOff() throws {
        #expect(AppSettings().checksForUpdates && !AppSettings().betaUpdates)
        let old = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(old.checksForUpdates && !old.betaUpdates)
        var changed = AppSettings()
        changed.checksForUpdates = false
        changed.betaUpdates = true
        let saved = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(changed))
        #expect(!saved.checksForUpdates && saved.betaUpdates)
    }

    @Test func aWrongFileIsAskedAboutAgain() throws {
        let r = try #require(try newest([release("v0.2.0")]))
        #expect(AppUpdateState.failed(r, wrongFile: true) == .idle)
        #expect(AppUpdateState.failed(r, wrongFile: false) == .available(r))
        #expect(AppUpdateState.idle.looksAgain && AppUpdateState.available(r).looksAgain)
        #expect(!AppUpdateState.checking.looksAgain && !AppUpdateState.downloading(r, 5).looksAgain && !AppUpdateState.ready(r).looksAgain)
    }

    @Test func theSettingsRowSaysWhereItIs() throws {
        let found = try #require(try newest([release("v0.2.0")]))
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func status(_ s: AppUpdateState, daysAgo: Double? = nil) -> String { s.status(running: "0.1.0", last: daysAgo.map { now.addingTimeInterval(-$0 * 86_400) }, now: now) }
        #expect(status(.idle) == "0.1.0 · Not checked yet" && status(.idle, daysAgo: 0) == "0.1.0 · Checked today")
        #expect(status(.idle, daysAgo: 1) == "0.1.0 · Checked yesterday" && status(.idle, daysAgo: 4) == "0.1.0 · Checked 4 days ago")
        #expect(status(.available(found)) == "0.2.0 is available" && AppUpdateState.available(found).button == "Update…")
        #expect(status(.downloading(found, 40)) == "Downloading… 40%" && AppUpdateState.downloading(found, 40).isBusy)
        #expect(status(.ready(found)) == "0.2.0 is ready" && AppUpdateState.ready(found).button == "Restart")
    }

    private func swap(_ app: URL, _ new: URL) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", AppUpdate.swap, "swap", app.path, new.path]
        try p.run()
        p.waitUntilExit()
    }

    @Test func theNewAppTakesTheOldOnesPlace() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("pesto swap \(UUID())")
        defer { try? fm.removeItem(at: dir) }
        let app = dir.appendingPathComponent("My Apps/Pesto.app"), new = dir.appendingPathComponent("new/Pesto.app")
        for (url, text) in [(app, "old"), (new, "new")] {
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url.appendingPathComponent("version"))
        }
        try swap(app, new)
        #expect(try String(contentsOf: app.appendingPathComponent("version"), encoding: .utf8) == "new")
        #expect(try fm.contentsOfDirectory(atPath: app.deletingLastPathComponent().path) == ["Pesto.app"])
        // Nothing to put there: the app stays.
        try swap(app, new)
        #expect(try String(contentsOf: app.appendingPathComponent("version"), encoding: .utf8) == "new")
    }
}

struct UpdateNoticeTests {
    private let release = AppRelease(version: AppVersion("0.2.0")!, notes: [], page: URL(string: "https://github.com")!,
                                     download: URL(string: "https://github.com")!, sha256: "")

    @Test func aReplacedBundleComesFirstUntilDismissed() {
        #expect(UpdateNotice.current(replacedBy: nil, update: .idle, dismissed: []) == nil)
        let notice = UpdateNotice.current(replacedBy: "2.0", update: .available(release), dismissed: [])
        #expect(notice?.version == "2.0" && notice?.kind == .replaced && notice?.button == "Restart")
        #expect(UpdateNotice.current(replacedBy: "2.0", update: .idle, dismissed: ["replaced 2.0"]) == nil)
    }

    @Test func eachStepOfAnUpdateHasItsOwnNotice() {
        let available = UpdateNotice.current(replacedBy: nil, update: .available(release), dismissed: [])
        #expect(available?.detail == "0.2.0" && available?.button == "Update…" && available?.toast == "Pesto 0.2.0 is available")
        #expect(UpdateNotice.current(replacedBy: nil, update: .checking, dismissed: []) == nil)
        #expect(UpdateNotice.current(replacedBy: nil, update: .downloading(release, 35), dismissed: [])?.detail == "35%")
        // Put away as available, it still says when it is ready.
        #expect(UpdateNotice.current(replacedBy: nil, update: .available(release), dismissed: ["available 0.2.0"]) == nil)
        #expect(UpdateNotice.current(replacedBy: nil, update: .ready(release), dismissed: ["available 0.2.0"])?.title == "Restart to update")
    }

    /// The banner is in the sidebar, so a window without one says it in a toast, once for each step.
    @Test func aHiddenSidebarGetsAToastOnce() {
        let notice = UpdateNotice.current(replacedBy: nil, update: .ready(release), dismissed: [])
        #expect(UpdateNotice.toast(notice, told: nil, sidebarVisible: true) == nil)
        #expect(UpdateNotice.toast(notice, told: nil, sidebarVisible: false) == notice)
        #expect(UpdateNotice.toast(notice, told: notice, sidebarVisible: false) == nil)
        #expect(UpdateNotice.toast(notice, told: nil, sidebarVisible: false, asking: true) == nil)
        let progress = UpdateNotice.current(replacedBy: nil, update: .downloading(release, 5), dismissed: [])
        #expect(UpdateNotice.toast(progress, told: nil, sidebarVisible: false) == nil)
    }
}
