import PestoCore
import Foundation
import Testing

/// Desktop apps' native messaging manifests Pesto writes itself, for someone who never imported from a browser (bug-847).
struct KnownNativeHostsTests {
    static let helper = KnownNativeHosts.onePassword.paths[0]

    /// With nothing imported, Pesto's folder had no 1Password manifest, so the extension's `connectNative` found no host
    /// and 1Password fell back to signing in on the web. With 1Password installed Pesto writes the manifest 1Password
    /// writes for Chrome.
    @Test(.bug(id: "bug-847"))
    func onePasswordInstalledGetsItsManifestWithoutAnImport() throws {
        let written = KnownNativeHosts.manifests(linked: [], exists: { $0 == Self.helper })
        #expect(written.map(\.file) == ["com.1password.1password.json"])
        let manifest = try #require(try JSONSerialization.jsonObject(with: written[0].data) as? [String: Any])
        #expect(manifest["name"] as? String == "com.1password.1password")
        #expect(manifest["path"] as? String == Self.helper)
        #expect(manifest["type"] as? String == "stdio")
        let origins = try #require(manifest["allowed_origins"] as? [String])
        #expect(origins.contains("chrome-extension://aeblfdkhhhdcdjpifhhbdiojplfjncoa/"), "the Web Store's 1Password")
        #expect(origins.count == 6)
    }

    /// Not installed: nothing written. Already linked from an imported browser, or the person's own file: that one
    /// stays, nothing written over it.
    @Test(.bug(id: "bug-847"))
    func onlyWhenInstalledAndNotAlreadyThere() {
        #expect(KnownNativeHosts.manifests(linked: [], exists: { _ in false }).isEmpty)
        #expect(KnownNativeHosts.manifests(linked: ["com.1password.1password.json"], exists: { $0 == Self.helper }).isEmpty)
        #expect(KnownNativeHosts.manifests(linked: ["com.other.json"], exists: { $0 == Self.helper }).count == 1)
    }

    static let bitwardenProxy = "/Applications/Bitwarden.app/Contents/MacOS/desktop_proxy"

    /// Bitwarden also writes its manifest only into the browsers it knows, so with nothing imported from Chrome (or
    /// an import from Zen or Firefox) the extension found no desktop app and "Unlock with biometrics" stayed off.
    /// With Bitwarden installed Pesto writes the manifest Bitwarden writes for Chrome: its `desktop_proxy` and the
    /// Chrome Web Store, Chrome beta, Edge and Opera extensions (Bitwarden's native-messaging.main.ts, 28 Nov 2026).
    @Test(.bug(id: "bug-920"), .bug(id: "bug-918"))
    func bitwardenInstalledGetsItsManifestWithoutAnImport() throws {
        let written = KnownNativeHosts.manifests(linked: [], exists: { $0 == Self.bitwardenProxy })
        #expect(written.map(\.file) == ["com.8bit.bitwarden.json"])
        let data = try #require(written.first?.data)
        let manifest = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(manifest["name"] as? String == "com.8bit.bitwarden")
        #expect(manifest["description"] as? String == "Bitwarden desktop <-> browser bridge")
        #expect(manifest["path"] as? String == Self.bitwardenProxy)
        #expect(manifest["type"] as? String == "stdio")
        #expect(manifest["allowed_origins"] as? [String] == [
            "chrome-extension://nngceckbapebfimnlniiiahkandclblb/", "chrome-extension://hccnnhgbibccigepcmlgppchkpfdophk/",
            "chrome-extension://jbkfoedolllekgbhcbcoahefnbanhhlh/", "chrome-extension://ccnckbpmaceehanjmeomladnmlffdjgn/",
        ])
    }

    /// A Bitwarden manifest already linked (from an imported Chrome, or the person's own copy) stays; with both apps
    /// installed and neither linked, both are written.
    @Test(.bug(id: "bug-920"))
    func bitwardenLinkedStaysAndBothAppsGetTheirs() {
        let both: (String) -> Bool = { $0 == Self.helper || $0 == Self.bitwardenProxy }
        #expect(KnownNativeHosts.manifests(linked: ["com.8bit.bitwarden.json"], exists: both).map(\.file) == ["com.1password.1password.json"])
        #expect(Set(KnownNativeHosts.manifests(linked: [], exists: both).map(\.file)) == ["com.1password.1password.json", "com.8bit.bitwarden.json"])
    }

    static let adGuardHelper = "/Applications/Adguard.app/Contents/MacOS/adguard-nm"

    /// AdGuard for Mac writes its manifest only into the folders of the browsers in its own list, and files Arc under
    /// Chrome's folder, so an import from Arc (or no import) left Pesto without it: the Browser Assistant's
    /// `connectNative` found no host and the popup said "AdGuard is not installed or configured incorrectly". With
    /// AdGuard installed Pesto writes the manifest AdGuard 2.20.3 writes for Chrome: its `adguard-nm` and the Browser
    /// Assistant's three Chrome extension ids, the Web Store's fbohpolgemkbfphodcfgnpjcmedcjhpn among them.
    @Test(.bug(id: "bug-1009"))
    func adGuardInstalledGetsItsManifestWithoutAnImport() throws {
        let written = KnownNativeHosts.manifests(linked: [], exists: { $0 == Self.adGuardHelper })
        #expect(written.map(\.file) == ["com.adguard.browser_extension_host.nm.json"])
        let data = try #require(written.first?.data)
        let manifest = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(manifest["name"] as? String == "com.adguard.browser_extension_host.nm")
        #expect(manifest["description"] as? String == "AdGuard Native message connector")
        #expect(manifest["path"] as? String == Self.adGuardHelper)
        #expect(manifest["type"] as? String == "stdio")
        #expect(manifest["allowed_origins"] as? [String] == [
            "chrome-extension://calilkfbhgibagenlbchfbiafnacldki/", "chrome-extension://hhaeiccdiaojoofohjiennalnphobkaf/",
            "chrome-extension://fbohpolgemkbfphodcfgnpjcmedcjhpn/",
        ])
        // Linked from a browser that has it (an import from Chrome), or the person's own copy: that one stays.
        #expect(KnownNativeHosts.manifests(linked: ["com.adguard.browser_extension_host.nm.json"], exists: { $0 == Self.adGuardHelper }).isEmpty)
    }

    static let protonPassHelper = "/Applications/Proton Pass.app/Contents/Helpers/proton_pass_nm_host.app/Contents/MacOS/proton_pass_nm_host"

    /// Proton Pass for Mac writes its host's manifest only into the browsers on its own list, so with nothing imported
    /// the extension's connectNative failed, it said the desktop app wasn't installed, and "Unlock with biometrics" never
    /// appeared. Pesto writes the manifest Proton Pass writes for Chrome (nm_install.rs, 6 Dec 2026).
    @Test(.bug(id: "bug-1285"))
    func protonPassInstalledGetsItsManifestWithoutAnImport() throws {
        let written = KnownNativeHosts.manifests(linked: [], exists: { $0 == Self.protonPassHelper })
        #expect(written.map(\.file) == ["me.proton.pass.nm.json"])
        let data = try #require(written.first?.data)
        let manifest = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(manifest["name"] as? String == "me.proton.pass.nm")
        #expect(manifest["description"] as? String == "Proton Pass host for native messaging with the desktop app")
        #expect(manifest["path"] as? String == Self.protonPassHelper)
        #expect(manifest["type"] as? String == "stdio")
        #expect(manifest["allowed_origins"] as? [String] == [
            "chrome-extension://ghmbeldphafepmbegfdlkpapadhbakde/", "chrome-extension://hlaiofkbmjenhgeinjlmkafaipackfjh/",
            "chrome-extension://gcllgfdnfnllodcaambdaknbipemelie/",
        ])
        #expect(KnownNativeHosts.manifests(linked: ["me.proton.pass.nm.json"], exists: { $0 == Self.protonPassHelper }).isEmpty,
                "one linked from Chrome, or the person's own, stays")
    }

    static let stopTheMadnessHelper = "/Applications/StopTheMadness Pro.app/Contents/MacOS/StopTheMadness Chrome.app/Contents/MacOS/StopTheMadness Chrome"

    /// StopTheMadness Pro saves its host's manifest where its save dialog opens, Chrome's folder, so after an import from
    /// Arc or Dia, or none, its extension logged "Specified native messaging host not found" and fell back to blocking
    /// the scripts that open new tabs (links in ChatGPT's answers did nothing). Pesto writes the manifest the app saves for
    /// Chrome: its helper and the ID Chromium gives the extension folder in the app (UnpackedCopies.linksInPlace).
    @Test(.bug(id: "bug-1328"))
    func stopTheMadnessProInstalledGetsItsManifestWithoutAnImport() throws {
        let written = KnownNativeHosts.manifests(linked: [], exists: { $0 == Self.stopTheMadnessHelper })
        #expect(written.map(\.file) == ["com.underpassapp.stopthemadnesspro.json"])
        let data = try #require(written.first?.data)
        let manifest = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(manifest["name"] as? String == "com.underpassapp.stopthemadnesspro")
        #expect(manifest["description"] as? String == "StopTheMadness Pro")
        #expect(manifest["path"] as? String == Self.stopTheMadnessHelper)
        #expect(manifest["type"] as? String == "stdio")
        #expect(manifest["allowed_origins"] as? [String] == ["chrome-extension://paflpghjhdjaeapkeiophohkhagfcjih/"])
        #expect(KnownNativeHosts.manifests(linked: ["com.underpassapp.stopthemadnesspro.json"],
                                           exists: { $0 == Self.stopTheMadnessHelper }).isEmpty,
                "one linked from Chrome, or the one the person saved into Pesto's folder, stays")
    }

    static let freeDownloadManagerHelper = "/Applications/Free Download Manager.app/Contents/MacOS/wenativehost"

    /// Free Download Manager installs its host's manifest only into Chrome's folder, so after an import from Arc, or none,
    /// its extension couldn't reach the app and never took a download over; people copied the file into Pesto's folder
    /// by hand. Pesto writes the manifest FDM writes for Chrome: its `wenativehost` and the Chrome and Edge extensions.
    @Test(.bug(id: "bug-1382"))
    func freeDownloadManagerInstalledGetsItsManifestWithoutAnImport() throws {
        let written = KnownNativeHosts.manifests(linked: [], exists: { $0 == Self.freeDownloadManagerHelper })
        #expect(written.map(\.file) == ["org.freedownloadmanager.fdm5.cnh.json"])
        let data = try #require(written.first?.data)
        let manifest = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(manifest["name"] as? String == "org.freedownloadmanager.fdm5.cnh")
        #expect(manifest["description"] as? String == "Free Download Manager")
        #expect(manifest["path"] as? String == Self.freeDownloadManagerHelper)
        #expect(manifest["type"] as? String == "stdio")
        #expect(manifest["allowed_origins"] as? [String] == [
            "chrome-extension://ahmpjcflkgiildlgicmcieglgoilbfdp/", "chrome-extension://mdfcjfioplkdchnhcpcobaheocanedjg/",
        ])
        #expect(KnownNativeHosts.manifests(linked: ["org.freedownloadmanager.fdm5.cnh.json"],
                                           exists: { $0 == Self.freeDownloadManagerHelper }).isEmpty,
                "one linked from Chrome, or the one the person copied into Pesto's folder, stays")
    }

    static let enpassHelper = "/Applications/Enpass.app/Contents/Helpers/EnpassNMHost.app/Contents/MacOS/EnpassNMHost"

    /// Enpass installs its host's manifest only into the browsers it knows, so in Pesto, with nothing imported from one of
    /// them, the extension found no `io.enpass.enpassnmhost` and showed "Error 403: the Enpass app denied access to the
    /// data". Pesto writes the manifest Enpass writes for Chrome: its EnpassNMHost inside Enpass.app and the Web Store
    /// extension.
    @Test(.bug(id: "bug-1473"))
    func enpassInstalledGetsItsManifestWithoutAnImport() throws {
        let written = KnownNativeHosts.manifests(linked: [], exists: { $0 == Self.enpassHelper })
        #expect(written.map(\.file) == ["io.enpass.enpassnmhost.json"])
        let data = try #require(written.first?.data)
        let manifest = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(manifest["name"] as? String == "io.enpass.enpassnmhost")
        #expect(manifest["path"] as? String == Self.enpassHelper)
        #expect(manifest["type"] as? String == "stdio")
        #expect(manifest["allowed_origins"] as? [String] == ["chrome-extension://kmcfomidfpdkfieipokbalgegidffkal/"])
        #expect(KnownNativeHosts.manifests(linked: ["io.enpass.enpassnmhost.json"], exists: { $0 == Self.enpassHelper }).isEmpty,
                "one linked from Chrome, or the one the person copied into Pesto's folder, stays")
    }

    static let home = "/Users/someone"
    static let claudeHost = "/Users/someone/.claude/chrome/chrome-native-host"

    static let allThree: (String) -> Bool = { [helper, bitwardenProxy, claudeHost].contains($0) }

    /// Pesto's own children as Chromium starts them, each in its working folder: a renderer and the GPU helper in /, the
    /// 1Password and Bitwarden helpers in their apps' folders, and Claude Code's helper in the folder of its script, which
    /// it keeps after the script's `exec` (`claude --chrome-native-host`, measured 30 Nov 2026).
    static let children: [(pid: Int32, folder: String)] = [
        (101, "/"), (102, "/"),
        (103, "/Applications/1Password.app/Contents/Library/LoginItems/1Password Browser Helper.app/Contents/MacOS"),
        (104, "/Applications/Bitwarden.app/Contents/MacOS"),
        (105, "/Users/someone/.claude/chrome"),
    ]
}
