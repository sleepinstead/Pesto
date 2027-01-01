import HashCore
import Testing

/// The menu of the sidebar's empty part, its top bar and its bottom row.
struct SpaceMenuLayoutTests {
    /// The profiles are in it too, and the way to change the sidebar (the owner, 29 Dec 2026).
    @Test(.bug(id: "bug-339"))
    func aFolderTheProfilesTheColorAndTheSidebarsSettings() {
        #expect(SpaceMenuLayout.sections() == [[.newFolder], [.profile, .color], [.customize]])
    }

    /// Settings doesn't list an incognito window, so its search engine is picked here (bug-413).
    @Test(.bug(id: "bug-413"))
    func anIncognitoWindowKeepsItsSearchEngine() {
        #expect(SpaceMenuLayout.sections(incognito: true) == [[.newFolder], [.color, .searchEngine], [.customize]])
    }

    @Test func aBlankWindowHasNoProfileToChange() {
        #expect(SpaceMenuLayout.sections(blank: true) == [[.newFolder], [.color, .manageProfiles], [.customize]])
    }
}
