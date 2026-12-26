import PestoCore
import Testing

/// bug-1503: the toast after ⌘D.
struct PinTabToastTests {
    @Test(.bug(id: "bug-1503"))
    func saysWhereTheTabWent() {
        #expect(PinTabToast.message(pinned: true, spaceTitle: "Work").spoken == "Pinned to Work")
        #expect(PinTabToast.message(pinned: false, spaceTitle: "Work").spoken == "Unpinned")
    }

    @Test(.bug(id: "bug-1503"))
    func aSpaceWithNoNameIsSpace() {
        #expect(PinTabToast.message(pinned: true, spaceTitle: "").spoken == "Pinned to Space")
    }

    /// The command bar's "Pin to <space> / <folder>" says so too, with the folder's own name (bug-1503 follow-up, 16 Dec).
    @Test(.bug(id: "bug-1503"))
    func aTabPutInAFolderSaysWhichFolder() {
        #expect(PinTabToast.message(folderTitle: "Release").spoken == "Pinned to Release")
        #expect(PinTabToast.message(folderTitle: "").spoken == "Pinned to Folder")
    }
}
