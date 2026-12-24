import PestoCore
import Testing

/// The space menu: one menu for the header and the dock's icons (bug-339).
struct SpaceMenuLayoutTests {
    /// The essentials, the same from the dock's icon as from the header (the owner, 24 Dec 2026): a space's profile, container,
    /// search engine and Export are on Settings ▸ Spaces, its header on Settings ▸ Sidebar.
    @Test(.bug(id: "bug-339"))
    func theSameShortMenuEverywhere() {
        for origin: SpaceMenuLayout.Origin in [.header, .dock] {
            #expect(SpaceMenuLayout.sections(from: origin) == [[.rename, .changeIcon, .color], [.newFolder], [.delete]])
        }
    }

    /// An incognito window's space can't be deleted, and Settings doesn't list it, so its search engine stays here (bug-413).
    @Test(.bug(id: "bug-413"))
    func anIncognitoSpaceKeepsItsSearchEngine() {
        #expect(SpaceMenuLayout.sections(incognito: true) == [[.rename, .changeIcon, .color, .searchEngine], [.newFolder]])
    }

    /// With the header hidden, Change Space Icon… goes only where no icon is on screen for its popover to point at:
    /// the list's empty part and the top bar. The dock's icon is on screen, so it keeps it.
    @Test func changeSpaceIconStaysWhereAnIconIsOnScreen() {
        #expect(SpaceMenuLayout.sections(headerHidden: true)[0] == [.rename, .color])
        #expect(SpaceMenuLayout.sections(headerHidden: true, from: .dock)[0] == [.rename, .changeIcon, .color])
    }

    /// From the dock on another space, Rename Space… and New Folder open that
    /// space first; Change Space Icon… points at the icon and the open space stays open.
    @Test(.bug(id: "bug-339"))
    func dockOpensTheSpaceForItsListAndHeader() {
        let switching: [SpaceMenuLayout.Item] = [.rename, .newFolder]
        for item in SpaceMenuLayout.sections().flatMap({ $0 }) {
            #expect(SpaceMenuLayout.opensSpaceFirst(item, from: .dock, spaceIsOpen: false) == switching.contains(item), "\(item)")
            #expect(!SpaceMenuLayout.opensSpaceFirst(item, from: .dock, spaceIsOpen: true), "\(item)")
            #expect(!SpaceMenuLayout.opensSpaceFirst(item, from: .header, spaceIsOpen: false), "\(item)")
        }
    }
}
