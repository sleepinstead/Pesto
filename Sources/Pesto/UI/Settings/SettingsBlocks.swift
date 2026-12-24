import SwiftUI

/// The blocks of `SettingsSection.Hosted`: lists of things, in SwiftUI, sat among the rows SettingsFormView draws.
@MainActor
enum SettingsBlocks {
    static func view(_ block: SettingsSection.Hosted, context: SettingsContext) -> AnyView {
        let nav = context.nav, actions = context.actions
        switch block {
        case .profiles: return context.hosted(ProfilesPane(nav: nav, actions: actions))
        case .profile: return context.hosted(ProfileDetailPane(nav: nav, actions: actions))
        case .spaces: return context.hosted(SpacesPane(nav: nav))
        case .space: return context.hosted(SpaceDetailPane(nav: nav))
        case .downloads: return context.hosted(DownloadsPane(nav: nav))
        case .extensions: return context.hosted(ExtensionsPane(actions: actions))
        case .shortcuts: return AnyView(EmptyView())   // SettingsFormView draws its own (SettingsShortcutsView)
        case .containers: return context.hosted(ContainersPage(actions: actions))
        case .blockLists: return context.hosted(BlockListRows())
        case .data: return context.hosted(DataPane(actions: actions))
        case .performance: return context.hosted(PerformancePane(nav: nav, actions: actions))
        }
    }
}
