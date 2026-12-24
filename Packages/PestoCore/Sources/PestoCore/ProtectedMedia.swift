import Foundation

/// Widevine, Google's module for protected music and video (Spotify, Netflix). It isn't Pesto's to ship, so it comes from
/// Google itself, and only when Settings ▸ Privacy ▸ "Play protected music and video" is turned on. The switch is the
/// module: on while it is in the data folder, so nothing about it syncs to another Mac.
public enum ProtectedMedia {
    /// Its folder in Chromium's data folder, with one folder in it for each version. Chromium looks there as it starts.
    public static let folder = "WidevineCdm"
    public static let library = "_platform_specific/mac_arm64/libwidevinecdm.dylib"
    /// Google's Apple developer team, which signed the library.
    public static let team = "EQHXZ8M8AV"
    static let id = "oimompecagnajdejgnnjijobebaeigek"

    /// Where Chrome asks for it.
    public static let feed = URL(string: "https://update.googleapis.com/service/update2/json")!

    /// What Chrome sends, without a version of macOS, an ID or anything else about this Mac.
    public static func question(chromium: String) -> Data {
        let body: [String: Any] = ["request": [
            "protocol": "3.1", "@os": "mac", "@updater": "chrome", "acceptformat": "crx3", "arch": "arm64", "nacl_arch": "arm64",
            "prodversion": chromium, "updaterversion": chromium, "os": ["platform": "Mac OS X", "arch": "arm64"],
            "app": [["appid": id, "version": "0.0.0.0", "enabled": true, "updatecheck": [String: String]()] as [String: Any]],
        ] as [String: Any]]
        return (try? JSONSerialization.data(withJSONObject: body, options: .sortedKeys)) ?? Data()
    }

    public struct Package: Equatable, Sendable {
        public let version: String
        public let url: URL
        public let sha256: String
    }

    /// The module Google's answer names: only over HTTPS and from Google's own download addresses.
    public static func package(in answer: Data) -> Package? {
        struct Answer: Decodable {
            struct Response: Decodable { let app: [App] }
            struct App: Decodable { let appid: String; let updatecheck: Check }
            struct Check: Decodable { let urls: URLs?; let manifest: Manifest? }
            struct URLs: Decodable { let url: [Base] }
            struct Base: Decodable { let codebase: String }
            struct Manifest: Decodable { let version: String; let packages: Packages }
            struct Packages: Decodable { let package: [File] }
            struct File: Decodable { let name: String; let hash_sha256: String }
            let response: Response
        }
        // It starts with a line that keeps web pages from running it.
        guard let start = answer.firstIndex(of: UInt8(ascii: "{")),
              let check = (try? JSONDecoder().decode(Answer.self, from: Data(answer[start...])))?.response.app.first(where: { $0.appid == id })?.updatecheck,
              let manifest = check.manifest, isVersion(manifest.version), let file = manifest.packages.package.first,
              file.hash_sha256.count == 64, !file.name.contains("/") else { return nil }
        let hosts: Set = ["dl.google.com", "www.google.com", "edgedl.me.gvt1.com"]
        let url = check.urls?.url.lazy.compactMap { URL(string: $0.codebase + file.name) }.first {
            $0.scheme == "https" && $0.host.map(hosts.contains) == true
        }
        return url.map { Package(version: manifest.version, url: $0, sha256: file.hash_sha256.lowercased()) }
    }

    /// The newest version among the names in its folder.
    public static func newest(in names: [String]) -> String? {
        names.filter(isVersion).max { $0.compare($1, options: .numeric) == .orderedAscending }
    }

    private static func isVersion(_ s: String) -> Bool { s.wholeMatch(of: #/\d+(\.\d+){3}/#) != nil }

    /// Services turn old versions away after a while, so one that is on is looked at once a week.
    public static func isDue(last: Date?, now: Date) -> Bool { last.map { abs(now.timeIntervalSince($0)) >= 7 * 24 * 3600 } ?? true }

    public enum State: Equatable, Sendable {
        case off, downloading(Int), on
        /// Chromium takes it up, or lets it go, as it starts.
        case restart(on: Bool)

        public var isOn: Bool { self != .off && self != .restart(on: false) }
        public var isBusy: Bool { if case .downloading = self { return true } else { return false } }
        /// What Settings says beside the switch.
        public var status: String {
            switch self {
            case .off, .on: return ""
            case .downloading(let percent): return "Downloading… \(percent)%"
            case .restart: return "Restart to finish"
            }
        }
    }
}
