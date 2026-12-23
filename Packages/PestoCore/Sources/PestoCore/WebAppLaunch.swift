import Foundation

/// A site installed as an app (bug-470) opened while Pesto is quit. Its launcher in Applications ▸ Web Apps is
/// Chrome's app shim: finding no browser running, it starts Pesto the way Chrome's starts Chrome
/// (AppShimController::FindOrLaunchChrome), hidden, with Chromium's --no-startup-window and the data folder it
/// belongs to (--user-data-dir), then asks it for the app's window (bug-2072).
public enum WebAppLaunch {
    /// Chromium's switch for a start without a browser window, which only a web app's launcher gives Pesto (Pesto's own
    /// starts and restarts give it none; Pesto hands Chromium its own copy of the switch, after the ones it was given).
    public static let noStartupWindow = "--no-startup-window"
    static let userDataDir = "--user-data-dir="

    /// Whether a web app's launcher started this Pesto, from its command line.
    public static func startedByLauncher(arguments: [String]) -> Bool {
        arguments.dropFirst().contains(noStartupWindow)
    }

    /// The data folder (PESTO_DATA_DIR) for a Pesto a web app's launcher started, when that isn't the default one: the
    /// launcher names Chromium's folder in it (`<folder>/Chromium`). nil keeps what the environment says: PESTO_DATA_DIR
    /// when it is set, the default folder (`defaultFolder`) otherwise. A copy of Pesto on a folder of its own (a test
    /// copy, a second Pesto) came back on the default folder, another Pesto's data. Folders compare through symbolic links,
    /// as Chromium names its own (bug-906).
    public static func dataFolder(arguments: [String], environment: [String: String], defaultFolder: String) -> String? {
        if let own = environment["PESTO_DATA_DIR"], !own.isEmpty { return nil }
        guard let chromium = arguments.dropFirst().last(where: { $0.hasPrefix(userDataDir) }).map({ String($0.dropFirst(userDataDir.count)) }),
              !chromium.isEmpty else { return nil }
        let url = URL(fileURLWithPath: chromium, isDirectory: true).standardizedFileURL
        guard url.lastPathComponent == "Chromium" else { return nil }
        let folder = url.deletingLastPathComponent()
        let resolved = { (u: URL) in u.resolvingSymlinksInPath().path }
        return resolved(folder) == resolved(URL(fileURLWithPath: defaultFolder, isDirectory: true).standardizedFileURL) ? nil : folder.path
    }
}
