import HashCore
import Testing

/// The Developer button's list and Developer Mode's dashed line (the owner's pick of four designs, 27 Dec 2026).
struct DeveloperMenuRowsTests {
    @Test func theToolsThenCaptureThenTheWayOut() {
        #expect(DeveloperMenuRows.sections == [
            ["jsConsole", "networkPanel", "inspectElement"],
            ["capturePage", "capturePortrait"],
            ["toggleDeveloperMode"],
        ])
        #expect(DeveloperMenuRows.sections.joined().allSatisfy { DeveloperMenuRows.title($0) != nil })
        #expect(DeveloperMenuRows.title("toggleDeveloperMode") == "Turn Off Developer Mode")
    }

    /// The row says Off: it shows only where Developer Mode is on, and this site alone loses it.
    @Test func turningItOffLeavesOtherSites() {
        var settings = AppSettings()
        settings.toggleDeveloperMode(url: "https://example.com/")
        settings.toggleDeveloperMode(url: "http://localhost:3000/a")
        #expect(!settings.isDeveloperMode(url: "http://localhost:3000/b"))
        #expect(settings.isDeveloperMode(url: "https://example.com/"))
    }

    @Test func theDashedLine() {
        #expect(DeveloperMark.lineWidth == 1)
        #expect(DeveloperMark.dash == [4, 3])
        #expect(DeveloperMark.opacity(onDark: true) < 0.5 && DeveloperMark.opacity(onDark: false) < 0.5)
    }
}
