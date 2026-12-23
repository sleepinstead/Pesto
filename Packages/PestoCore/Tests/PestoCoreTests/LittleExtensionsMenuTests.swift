import PestoCore
import Testing

/// The Little Window's extensions popover and its address pill's left slot, measured on Arc 1.175.0 (bug-1157).
struct LittleExtensionsMenuTests {
    /// The puzzle piece shows only while the page's profile has an extension to list; Pesto drew it always and a
    /// click did nothing.
    @Test(.bug(id: "bug-1157"))
    func thePuzzleShowsOnlyWithExtensions() {
        #expect(!LittleExtensionsMenu.showsButton(extensions: 0))
        #expect(LittleExtensionsMenu.showsButton(extensions: 1))
    }

    /// Rows go by name, as Arc lists them ("1Password" first, "adtraction" before
    /// "Ahrefs").
    @Test(.bug(id: "bug-1157"))
    func rowsGoByName() {
        let names = LittleExtensionsMenu.order(["Vercel", "Ahrefs SEO Toolbar", "1Password", "adtraction"]) { $0 }
        #expect(names == ["1Password", "adtraction", "Ahrefs SEO Toolbar", "Vercel"])
    }

    /// The profile indicator sits at the pill's left, where the magnifier or the padlock would be; Pesto drew it
    /// at the right beside the puzzle. An insecure page's padlock then goes in the label, before the address.
    @Test(.bug(id: "bug-1157"))
    func theProfileIndicatorTakesTheLeftSlot() {
        #expect(LittleAddressAccessory.pick(showsProfile: true, insecure: false) == .profileIndicator)
        #expect(LittleAddressAccessory.pick(showsProfile: true, insecure: true) == .profileIndicator)
        #expect(LittleAddressAccessory.pick(showsProfile: false, insecure: true) == .insecureIcon)
        #expect(LittleAddressAccessory.pick(showsProfile: false, insecure: false) == .search)
        #expect(LittleAddressAccessory.padlockInLabel(showsProfile: true, insecure: true))
        #expect(!LittleAddressAccessory.padlockInLabel(showsProfile: false, insecure: true))
        #expect(!LittleAddressAccessory.padlockInLabel(showsProfile: true, insecure: false))
    }
}
