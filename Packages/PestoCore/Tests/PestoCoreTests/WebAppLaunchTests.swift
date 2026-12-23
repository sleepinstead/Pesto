import PestoCore
import Foundation
import Testing

/// A site installed as an app, opened while Pesto is quit: its launcher (Chrome's app shim) starts Pesto the way Chrome's
/// starts Chrome, with --no-startup-window, and only the app's window comes up (bug-2072).
struct WebAppLaunchTests {
    /// What Chrome's app shim (AppShimController::FindOrLaunchChrome) gives the browser it starts.
    static let launcherArguments = ["/Applications/Pesto.app/Contents/MacOS/Pesto",
                                    "--user-data-dir=/Users/me/Library/Application Support/Pesto/Chromium",
                                    "--no-startup-window"]

    @Test(.bug(id: "bug-2072"))
    func aWebAppsLauncherStartsPestoWithoutItsBrowserWindows() {
        #expect(WebAppLaunch.startedByLauncher(arguments: Self.launcherArguments))
        let launch = LaunchStart.launch(firstRun: false, withLinks: false,
                                        byWebApp: WebAppLaunch.startedByLauncher(arguments: Self.launcherArguments))
        #expect(launch == .forWebApp)
        #expect(!LaunchStart.showsBrowserWindows(launch), "Safari's and Chrome's web apps open only the app's window")
        #expect(!LaunchStart.startsOnNewTab(enabled: true, launch: launch), "no window, so no command bar either")
    }

    @Test(.bug(id: "bug-2072"))
    func everyOtherStartShowsTheWindows() {
        #expect(!WebAppLaunch.startedByLauncher(arguments: ["/Applications/Pesto.app/Contents/MacOS/Pesto"]))
        // Finder, the Dock and `open` add -psn_… on older macOS, a test adds Chromium switches of its own.
        #expect(!WebAppLaunch.startedByLauncher(arguments: ["Pesto", "-psn_0_12345", "--force-device-scale-factor=2"]))
        for launch in [LaunchStart.Launch.opened, .forLink, .firstRun] {
            #expect(LaunchStart.showsBrowserWindows(launch))
        }
        #expect(LaunchStart.launch(firstRun: false, withLinks: false, byWebApp: false) == .opened)
    }

    @Test(.bug(id: "bug-2072"))
    func aLinkOrOnboardingStillShowsAWindow() {
        // A link that came with the launch shows its tab; a first run (no data, so no web app either) its onboarding.
        #expect(LaunchStart.launch(firstRun: false, withLinks: true, byWebApp: true) == .forLink)
        #expect(LaunchStart.launch(firstRun: true, withLinks: false, byWebApp: true) == .firstRun)
    }

    // The launcher names the data folder its app belongs to (--user-data-dir, Pesto's Chromium folder in it). A copy of
    // Pesto on a folder of its own (PESTO_DATA_DIR: a test copy, a second Pesto) that a web app's launcher starts again came
    // up on the default folder: another Pesto's data, under that Pesto's profile lock.

    @Test(.bug(id: "bug-2072"))
    func aLauncherOfACopyOnItsOwnFolderBringsItBackOnThatFolder() {
        let args = ["Pesto", "--user-data-dir=/tmp/copy/Chromium", "--no-startup-window"]
        #expect(WebAppLaunch.dataFolder(arguments: args, environment: [:], defaultFolder: "/Users/me/Library/Application Support/Pesto")
                == "/tmp/copy")
    }

    @Test(.bug(id: "bug-2072"))
    func theDefaultFolderAndAnOwnFolderStayAsTheyAre() {
        let defaultFolder = "/Users/me/Library/Application Support/Pesto"
        #expect(WebAppLaunch.dataFolder(arguments: Self.launcherArguments, environment: [:], defaultFolder: defaultFolder) == nil)
        // PESTO_DATA_DIR given: that is the folder.
        #expect(WebAppLaunch.dataFolder(arguments: ["Pesto", "--user-data-dir=/tmp/copy/Chromium"],
                                        environment: ["PESTO_DATA_DIR": "/tmp/mine"], defaultFolder: defaultFolder) == nil)
        // No switch, or one that isn't a Pesto data folder's Chromium folder (a bench's own Chromium switch).
        #expect(WebAppLaunch.dataFolder(arguments: ["Pesto"], environment: [:], defaultFolder: defaultFolder) == nil)
        #expect(WebAppLaunch.dataFolder(arguments: ["Pesto", "--user-data-dir=/tmp/profile"], environment: [:],
                                        defaultFolder: defaultFolder) == nil)
        #expect(WebAppLaunch.dataFolder(arguments: ["Pesto", "--user-data-dir="], environment: [:], defaultFolder: defaultFolder) == nil)
    }

    @Test(.bug(id: "bug-2072"))
    func theDefaultFolderThroughASymbolicLinkIsStillTheDefault() throws {
        // A data folder moved to another disk with a link left in its place (bug-906): Chromium, and so the launcher,
        // names the folder the link leads to.
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("webapp-launch-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appendingPathComponent("Moved/Pesto")
        try FileManager.default.createDirectory(at: real.appendingPathComponent("Chromium"), withIntermediateDirectories: true)
        let link = root.appendingPathComponent("Pesto")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let args = ["Pesto", "--user-data-dir=" + real.appendingPathComponent("Chromium").resolvingSymlinksInPath().path]
        #expect(WebAppLaunch.dataFolder(arguments: args, environment: [:], defaultFolder: link.path) == nil)
    }
}
