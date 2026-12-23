import PestoCore
import Testing

/// The space menu: one menu for the header and the dock's icons (bug-339).
struct SpaceMenuLayoutTests {
    /// Arc 1.172.2's menu on a dock icon is the header's, item for item: no Edit Space…, Move
    /// Left or Move Right.
    @Test(.bug(id: "bug-339"))
    func dockShowsArcsWholeSpaceMenu() {
        #expect(SpaceMenuLayout.sections(spaceCount: 3) == [
            [.changeIcon, .rename, .color, .setProfile, .searchEngine],
            [.newFolder, .liveFolders],
            [.export],
            [.delete],
        ])
        // With one space, Hide Space Header too.
        #expect(SpaceMenuLayout.sections(spaceCount: 1)[3] == [.hideSpaceHeader])
    }

    /// An incognito window's space menu leaves out what an incognito space can't do, as Spaces ▸
    /// Change Profile and Delete Space are off in its window: its pages load in
    /// one off-the-record context whatever profile it names, its tabs never move into a saved
    /// space (Export), and live folders aren't made there (bug-413).
    @Test(.bug(id: "bug-413"))
    func incognitoSpaceOffersNoProfile() {
        for count in [1, 3] {
            #expect(SpaceMenuLayout.sections(spaceCount: count, incognito: true) == [
                [.changeIcon, .rename, .color, .searchEngine],
                [.newFolder],
            ])
        }
    }

    /// Arc 1.176.0 opens the header's menu from the sidebar's empty part too (captured 30 Nov 2026). With one
    /// space and its header hidden that is the only way to it: Show Space Header takes Hide Space Header's place,
    /// and Change Space Icon… goes, with no icon on screen for its popover to point at. Rename Space… stays: from
    /// there it opens a dialog, which needs no header.
    @Test func hiddenHeaderMenuOffersTheHeaderBack() {
        #expect(SpaceMenuLayout.sections(spaceCount: 1, headerHidden: true) == [
            [.rename, .color, .setProfile, .searchEngine],
            [.newFolder, .liveFolders],
            [.export],
            [.showSpaceHeader],
            [.delete],
        ])
        #expect(SpaceMenuLayout.sections(spaceCount: 1, headerHidden: false) == SpaceMenuLayout.sections(spaceCount: 1))
    }

    /// Settings ▸ Tabs ▸ Space header off hides the header with any number of spaces, and Show Space Header, which
    /// turns the switch back on, is offered with three spaces as with one, wherever the menu opens.
    @Test func spaceHeaderSwitchOffOffersTheHeaderBackWithAnyNumberOfSpaces() {
        #expect(SpaceMenuLayout.sections(spaceCount: 3, headerHidden: true) == [
            [.rename, .color, .setProfile, .searchEngine],
            [.newFolder, .liveFolders],
            [.export],
            [.showSpaceHeader],
            [.delete],
        ])
        #expect(SpaceMenuLayout.sections(spaceCount: 3, headerHidden: true, from: .dock)[3] == [.showSpaceHeader])
    }

    /// With the header hidden, Change Space Icon… goes only where no icon is on screen for its popover to point at:
    /// the list's empty part and the top bar. The dock's icon is on screen, so it keeps it.
    @Test func changeSpaceIconStaysWhereAnIconIsOnScreen() {
        for count in [1, 3] {
            #expect(SpaceMenuLayout.sections(spaceCount: count, headerHidden: true)[0].first == .rename, "\(count)")
            for origin: SpaceMenuLayout.Origin in [.dock] {
                #expect(SpaceMenuLayout.sections(spaceCount: count, headerHidden: true, from: origin)[0]
                        == [.changeIcon, .rename, .color, .setProfile, .searchEngine], "\(origin) \(count)")
            }
        }
    }

    /// From the dock on another space, Rename Space… and New Folder open that
    /// space first; Change Space Icon… points at the icon and the open space stays open.
    @Test(.bug(id: "bug-339"))
    func dockOpensTheSpaceForItsListAndHeader() {
        let switching: [SpaceMenuLayout.Item] = [.rename, .newFolder]
        for item in SpaceMenuLayout.sections(spaceCount: 1).flatMap({ $0 }) {
            #expect(SpaceMenuLayout.opensSpaceFirst(item, from: .dock, spaceIsOpen: false) == switching.contains(item), "\(item)")
            #expect(!SpaceMenuLayout.opensSpaceFirst(item, from: .dock, spaceIsOpen: true), "\(item)")
            #expect(!SpaceMenuLayout.opensSpaceFirst(item, from: .header, spaceIsOpen: false), "\(item)")
        }
    }

    /// bug-1749: a space on Default picks its default container from its menu, right after Set Profile; a space
    /// on a profile, or with no containers left, has no such row.
    @Test(.bug(id: "bug-1749"))
    func aSpaceOnDefaultOffersADefaultContainer() {
        #expect(SpaceMenuLayout.sections(spaceCount: 3, containers: true)[0]
            == [.changeIcon, .rename, .color, .setProfile, .defaultContainer, .searchEngine])
        #expect(!SpaceMenuLayout.sections(spaceCount: 3)[0].contains(.defaultContainer))
        #expect(!SpaceMenuLayout.sections(spaceCount: 3, incognito: true, containers: true).joined().contains(.defaultContainer))
    }
}
