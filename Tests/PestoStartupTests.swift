@main
enum PestoStartupTests {
    static func main() {
        let args = ["Pesto", "https://example.org"]
        let offline = "--disable-background-networking"
        let launch = PestoStartup.launchArguments(args)
        precondition(!launch.contains(offline))
        precondition(launch.starts(with: args))
        precondition(launch.contains("--disable-sync"))
        precondition(launch.contains("--optimization-guide-performance-class=8"))
        precondition(launch.contains("--disable-features=" + PestoStartup.disabled.joined(separator: ",")))
        precondition(PestoStartup.launchArguments(launch) == launch)
        // chrome://settings had an "AI innovations" page for these.
        precondition(Set(["AimEnabled", "GoogleSearchAiModeWorkspace", "SkillsEnabled"]).isSubset(of: PestoStartup.disabled))
        let optedOut = PestoStartup.launchArguments(args + [offline])
        precondition(optedOut.contains(offline))
        precondition(PestoStartup.launchArguments(optedOut) == optedOut)
        // Protected media (Widevine) needs Chromium's add-on parts read from disk. None is ever asked for online.
        precondition(launch.contains("--disable-component-update") && !launch.contains { $0.hasPrefix("--component-updater=") })
        let media = PestoStartup.launchArguments(launch + ["--component-updater=url-source=https://example.com/"], protectedMedia: true)
        precondition(!media.contains("--disable-component-update"))
        precondition(media.filter { $0.hasPrefix("--component-updater=") } == ["--component-updater=url-source=http://127.0.0.1:9/"])
        precondition(PestoStartup.launchArguments(media, protectedMedia: true) == media)
        precondition(PestoStartup.launchArguments(media).contains("--disable-component-update"), "turned off again")
        // Nothing asks Google which accounts are signed in (bug-2312).
        let accounts = PestoStartup.launchArguments(args + ["--gaia-url=https://accounts.google.com"]).filter { $0.hasPrefix("--gaia-url=") }
        precondition(accounts == ["--gaia-url=http://127.0.0.1:9"])
        // The search engine hears of nothing but searches (bug-2313).
        precondition(Set(["PreconnectToSearch", "SearchEnginePreconnect2"]).isSubset(of: PestoStartup.disabled))
        // Started as "Pesto" (a name, not a path), it stopped with "could not apply its startup settings".
        precondition(PestoStartup.executable(bundled: "/Applications/Pesto.app/Contents/MacOS/Pesto", argument: "Pesto")
            == "/Applications/Pesto.app/Contents/MacOS/Pesto")
        precondition(PestoStartup.executable(bundled: nil, argument: "/tmp/Pesto") == "/tmp/Pesto")
        print("Startup checks passed")
    }
}
