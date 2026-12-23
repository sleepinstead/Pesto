import PestoCore
import Testing

/// The Pesto menu: settings, data and updates. No sharing of the app, as Pesto has none.
struct AppMenuTests {
    @Test func theRows() {
        #expect(AppMenu.sections == [["settings", "setDefaultBrowser", "clearBrowsingData"], ["importData", "checkForUpdates"]])
    }
}

/// Services ▸ ends the import section, as in Arc 1.178.2's app menu (read over
/// Accessibility). The app registers it as AppKit's Services menu.
struct AppMenuServicesTests {
    @Test(.bug(id: "bug-2205"))
    func servicesEndsTheImportSection() {
        #expect(AppMenu.sections[AppMenu.servicesAfterSection].last == "checkForUpdates")
        #expect(AppMenu.servicesTitle == "Services")
    }
}
