import PestoEngine
import Foundation

/// Settings ▸ Profiles ▸ "Check spelling while typing" (bug-715): Chromium's per-profile
/// browser.enable_spellchecking (PestoCore SpellCheck), read live or from the profile's Preferences
/// file, written while the profile is loaded.
enum SpellCheckSetting {
    /// `profilePath`: the Chromium profile folder, nil for Default.
    static func isOn(profilePath: String?) -> Bool {
        if let json = PestoEngineRuntime.preference(SpellCheck.pref, forProfile: profilePath) { return SpellCheck.isOn(prefJSON: json) }
        let folder = profilePath.map { URL(fileURLWithPath: $0) } ?? AppPaths.chromiumCache.appendingPathComponent("Default")
        return (try? Data(contentsOf: folder.appendingPathComponent("Preferences"))).map(SpellCheck.isOn(preferencesFile:)) ?? true
    }

    /// False when Chromium hasn't loaded the profile (no space uses it yet).
    @discardableResult
    static func set(_ on: Bool, profilePath: String?) -> Bool {
        let ok = PestoEngineRuntime.setPreference(SpellCheck.pref, json: SpellCheck.json(on: on), forProfile: profilePath)
        PestoLog.note("spell check \(on ? "on" : "off") in \(profilePath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Default"): \(ok ? "set" : "not loaded")")
        return ok
    }
}
