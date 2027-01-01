@main
enum HashStartupTests {
    static func main() {
        let args = ["Hash", "https://example.org"]
        let offline = "--disable-background-networking"
        let launch = HashStartup.launchArguments(args)
        precondition(!launch.contains(offline))
        precondition(launch.starts(with: args))
        precondition(launch.contains("--disable-sync"))
        precondition(launch.contains("--optimization-guide-performance-class=8"))
        precondition(launch.contains("--disable-features=" + HashStartup.disabled.joined(separator: ",")))
        precondition(HashStartup.launchArguments(launch) == launch)
        // chrome://settings had an "AI innovations" page for these.
        precondition(Set(["AimEnabled", "GoogleSearchAiModeWorkspace", "SkillsEnabled"]).isSubset(of: HashStartup.disabled))
        let optedOut = HashStartup.launchArguments(args + [offline])
        precondition(optedOut.contains(offline))
        precondition(HashStartup.launchArguments(optedOut) == optedOut)
        // Protected media (Widevine) needs Chromium's add-on parts read from disk. None is ever asked for online.
        precondition(launch.contains("--disable-component-update") && !launch.contains { $0.hasPrefix("--component-updater=") })
        let media = HashStartup.launchArguments(launch + ["--component-updater=url-source=https://example.com/"], protectedMedia: true)
        precondition(!media.contains("--disable-component-update"))
        precondition(media.filter { $0.hasPrefix("--component-updater=") } == ["--component-updater=url-source=http://127.0.0.1:9/"])
        precondition(HashStartup.launchArguments(media, protectedMedia: true) == media)
        precondition(HashStartup.launchArguments(media).contains("--disable-component-update"), "turned off again")
        // Nothing asks Google which accounts are signed in (bug-2312).
        let accounts = HashStartup.launchArguments(args + ["--gaia-url=https://accounts.google.com"]).filter { $0.hasPrefix("--gaia-url=") }
        precondition(accounts == ["--gaia-url=http://127.0.0.1:9"])
        // The search engine hears of nothing but searches (bug-2313).
        precondition(Set(["PreconnectToSearch", "SearchEnginePreconnect2"]).isSubset(of: HashStartup.disabled))
        // Started as "Hash" (a name, not a path), it stopped with "could not apply its startup settings".
        precondition(HashStartup.executable(bundled: "/Applications/Hash.app/Contents/MacOS/Hash", argument: "Hash")
            == "/Applications/Hash.app/Contents/MacOS/Hash")
        precondition(HashStartup.executable(bundled: nil, argument: "/tmp/Hash") == "/tmp/Hash")
        print("Startup checks passed")
    }
}
