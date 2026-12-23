import PestoCore
import Testing

struct EngineDialogTests {
    private typealias E = EngineDialog.Element

    /// As the engine's sign-in dialog reads (159.0.8154.113).
    private let signIn = [E(role: "AXUnknown"), E(role: "AXGroup", subrole: "AXApplicationDialog", text: "Sign in"), E(role: "AXHeading", text: "Sign in"),
                          E(role: "AXStaticText", text: "http://shop.example"),
                          E(role: "AXStaticText", text: "Your connection to this site is not private"),
                          E(role: "AXStaticText", text: "Username"), E(role: "AXTextField", text: "Username"),
                          E(role: "AXStaticText", text: "Password"), E(role: "AXTextField", subrole: "AXSecureTextField", text: "Password"),
                          E(role: "AXButton", text: "Cancel"), E(role: "AXButton", text: "Sign In")]

    @Test func aSignInKeepsItsWordsAndKnowsItsFieldsAndButtons() throws {
        let dialog = try #require(EngineDialog(signIn))
        #expect(dialog.title == "Sign in")
        #expect(dialog.message == "http://shop.example\nYour connection to this site is not private")
        #expect(dialog.fields == ["Username", "Password"])
        #expect(dialog.fieldIndices == [6, 8])
        #expect(dialog.accept == "Sign In" && dialog.acceptIndex == 10)
        #expect(dialog.cancel == "Cancel" && dialog.cancelIndex == 9)
    }

    @Test func aQuestionHasNoFields() throws {
        let dialog = try #require(EngineDialog([E(role: "AXHeading", text: "Confirm Form Resubmission"), E(role: "AXScrollArea"), E(role: "AXStaticText", text: "Do you want to continue?"),
                                                E(role: "AXButton", text: "Cancel"), E(role: "AXButton", text: "Continue")]))
        #expect(dialog.fields.isEmpty)
        #expect(dialog.accept == "Continue")
    }

    @Test func aDialogWithMoreInItKeepsChromiumsLook() {
        #expect(EngineDialog(signIn + [E(role: "AXCheckBox", text: "Remember me")]) == nil)
        #expect(EngineDialog(signIn + [E(role: "AXImage")]) == nil)
        #expect(EngineDialog(signIn + [E(role: "AXButton", text: "More")]) == nil)
        #expect(EngineDialog([E(role: "AXHeading", text: "A"), E(role: "AXButton")]) == nil)
        #expect(EngineDialog([E(role: "AXHeading", text: "A"), E(role: "AXTextField", text: "Name"), E(role: "AXButton", text: "OK")]) == nil)
        #expect(EngineDialog([E(role: "AXStaticText", text: "No heading"), E(role: "AXButton", text: "OK")]) == nil)
        #expect(EngineDialog([]) == nil)
    }
}
