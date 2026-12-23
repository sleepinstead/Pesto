import Foundation
import os

enum NativeMessagingHosts {

    static func link(into profileRoot: URL) {
        let fm = FileManager.default
        let dest = profileRoot.appendingPathComponent("NativeMessagingHosts", isDirectory: true)
        try? fm.createDirectory(at: dest, withIntermediateDirectories: true)
        let ownLinks = ((try? fm.contentsOfDirectory(atPath: dest.path)) ?? []).map { dest.appendingPathComponent($0) }
            .filter { (try? $0.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true }
        let imported = importedBrowsers(migratingFrom: ownLinks)

        for link in ownLinks { try? fm.removeItem(at: link) }

        // Link only explicitly supported desktop apps, even after an import.
        let supported = Set(KnownNativeHosts.all.map(\.fileName))
        let folders = OtherBrowserData.nativeMessagingFolders(browsers, imported: imported, system: systemFolders)
        for dir in folders.map({ URL(fileURLWithPath: $0, isDirectory: true) }) {
            for name in (try? fm.contentsOfDirectory(atPath: dir.path)) ?? [] where name.hasSuffix(".json") && supported.contains(name) {
                let link = dest.appendingPathComponent(name)
                if (try? link.checkResourceIsReachable()) == true { continue }
                try? fm.createSymbolicLink(at: link, withDestinationURL: dir.appendingPathComponent(name))
            }
        }

        let linked = Set((try? fm.contentsOfDirectory(atPath: dest.path)) ?? [])
        let known = AppPaths.file("KnownNativeHosts")
        for manifest in KnownNativeHosts.manifests(linked: linked, exists: { fm.isExecutableFile(atPath: $0) }) {
            try? fm.createDirectory(at: known, withIntermediateDirectories: true)
            let file = known.appendingPathComponent(manifest.file)
            if (try? Data(contentsOf: file)) != manifest.data { try? manifest.data.write(to: file, options: .atomic) }
            try? fm.createSymbolicLink(at: dest.appendingPathComponent(manifest.file), withDestinationURL: file)
        }
    }
    private static let relinkQueue = DispatchQueue(label: "local.armaan.pestobrowser.native-messaging-hosts", qos: .utility)
    /// The person started an import from `source`: Pesto may read its folder from now on, so its
    /// manifests link at once (Chromium reads them each time an extension connects) and at
    /// every launch after. The link runs on the queue `relink` uses, so it never runs beside one.
    static func recordImport(from source: ImportSource, into profileRoot: URL) {
        let before = importedBrowsers()
        let after = before.adding(source.id)
        guard after != before else { return }
        save(after)
        relinkQueue.async { link(into: profileRoot) }
    }

    /// The browsers imported from. Pesto from before bug-757 had no such file and linked every
    /// browser's manifests: the browsers its links still point into count as imported from.
    /// The launch-time link passes Pesto's own links (`migratingFrom`) and writes the result, so the
    /// file exists from the first launch on.
    static func importedBrowsers(migratingFrom links: [URL]? = nil) -> ImportedBrowsers {
        if let data = try? Data(contentsOf: importedFile),
           let list = try? JSONDecoder().decode(ImportedBrowsers.self, from: data) { return list }
        guard let links else { return ImportedBrowsers() }
        let targets = links.compactMap { try? FileManager.default.destinationOfSymbolicLink(atPath: $0.path) }
        let migrated = ImportedBrowsers.migrated(linkTargets: targets, browsers: browsers)
        save(migrated)
        return migrated
    }

    private static var importedFile: URL { AppPaths.file("imported-browsers.json") }

    private static func save(_ list: ImportedBrowsers) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(list) else { return }
        try? data.write(to: importedFile, options: .atomic)
    }


    private static var browsers: [OtherBrowserData.Browser] {
        ImportSource.allCases.filter { [.chromium, .arc, .dia].contains($0.kind) }.map(\.otherBrowser)
    }

    /// System-wide installs (all users), per browser; macOS doesn't keep these from other apps.
    private static let systemFolders = [
        "/Library/Google/Chrome/NativeMessagingHosts",
        "/Library/Application Support/Chromium/NativeMessagingHosts",
        "/Library/Microsoft/Edge/NativeMessagingHosts",
        "/Library/Application Support/BraveSoftware/Brave-Browser/NativeMessagingHosts",
    ]
}
