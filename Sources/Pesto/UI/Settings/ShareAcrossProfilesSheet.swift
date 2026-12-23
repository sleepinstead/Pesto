import PestoCore
import SwiftUI

/// Settings ▸ Extensions ▸ Share across Profiles… (bug-595's follow-up): the extension set up in one
/// profile goes into the profiles checked here, which use that profile's settings and sign-in for it. Its own profile
/// is always checked; Select All checks every other one. Profiles made later aren't added on their own.
struct ShareAcrossProfilesSheet: View {
    let entry: ExtensionStore.Entry
    let home: String
    let profiles: [(folder: String, name: String)]
    /// The picked profiles (home among them), or nil for Cancel.
    let done: ([String]?) -> Void

    @State private var picked: Set<String> = []

    private var ordered: [(folder: String, name: String)] {
        ExtensionsLayout.shareChecklist(home: home, allProfiles: profiles.map(\.folder))
            .compactMap { folder in profiles.first { $0.folder == folder } }
    }

    private var others: [String] { profiles.map(\.folder).filter { $0 != home } }

    var body: some View {
        SettingsSheetFrame("Share “\(entry.name)” across Profiles",
                           about: "The profiles you check use \(name(home))’s settings and sign-in for it, and Pesto installs it from the Chrome Web Store "
                               + "where it’s missing. Websites’ cookies and logins stay each profile’s own.",
                           width: 420, height: min(420, 208 + CGFloat(ordered.count) * 44), close: { done(nil) }) {
            VStack(spacing: 0) {
                SettingsSheetList(isEmpty: false, empty: "") {
                    ForEach(ordered, id: \.folder) { p in
                        if p.folder != ordered.first?.folder { SettingsCardDivider() }
                        SettingsToggleRow(p.name, detail: p.folder == home ? "Set up here" : "",
                                          isOn: Binding(get: { p.folder == home || picked.contains(p.folder) },
                                                        set: { on in if on { picked.insert(p.folder) } else { picked.remove(p.folder) } }))
                            .disabled(p.folder == home)
                    }
                }
                HStack(spacing: 8) {
                    Button(picked.isSuperset(of: others) ? "Select None" : "Select All") {
                        picked = picked.isSuperset(of: others) ? [] : Set(others)
                    }
                    .disabled(others.isEmpty)
                    Spacer()
                    Button("Cancel") { done(nil) }
                    Button("Share") { done(ordered.map(\.folder).filter { $0 == home || picked.contains($0) }) }
                        .buttonStyle(PestoButtonStyle(kind: .hue(.blue), size: .small))
                        .keyboardShortcut(.defaultAction)
                        .disabled(picked.isEmpty)
                }
                .padding(.horizontal, 20).padding(.bottom, 20)
            }
        }
        .onAppear {
            // Profiles that have it already start checked: sharing them is the usual reason to be here.
            picked = Set(others.filter { entry.profiles?.contains($0) == true })
        }
    }

    private func name(_ folder: String) -> String { profiles.first { $0.folder == folder }?.name ?? folder }
}
