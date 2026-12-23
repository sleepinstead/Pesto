import PestoCore
import Testing

/// The address field's buttons under the pointer: Copy Link, Pin and Site Settings, as in Dia.
struct AddressControlsTests {
    @Test func aWideFieldHasAllThreeInDiasOrder() {
        #expect(AddressControls.shown(width: 600, canPin: true) == [.copyLink, .pin, .siteSettings])
        #expect(AddressControls.shown(width: 600, canPin: false) == [.copyLink, .siteSettings])
    }

    @Test func aNarrowFieldKeepsItsAddressReadable() {
        for width in stride(from: 0.0, through: 400, by: 1) {
            let shown = AddressControls.shown(width: width, canPin: true)
            let left = width - AddressControls.textInset - AddressControls.room(count: shown.count)
            #expect(shown.isEmpty || left >= AddressControls.minimumText)
            #expect(shown == Array(AddressControls.Item.allCases.suffix(shown.count)))
        }
        #expect(AddressControls.shown(width: 130, canPin: true) == [.siteSettings])
        #expect(AddressControls.room(count: 0) == 0)
    }

    /// The box under the pointer was 24 pt, thinner than Dia's.
    @Test(.bug(id: "bug-2289")) func theFieldIsAsTallAsDias() {
        #expect(ToolbarOptions.Height.allCases.map { AddressControls.fieldHeight(bar: $0.points) } == [28, 30, 36])
    }
}
