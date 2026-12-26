import PestoCore
import Testing

@Suite struct VerificationCodeTextTests {
    @Test(arguments: [("123 456", "123456"), ("123-456", "123456"), (" 9041\n", "9041"), ("G-482913", "G482913"), ("", "")])
    func keepsOnlyTheCode(typed: String, code: String) { #expect(VerificationCodeText.clean(typed) == code) }

    /// Most sites send six digits, some four and some eight: none of them may be left with Fill off.
    @Test func fillWaitsForTheShortestCode() {
        #expect(!VerificationCodeText.isComplete(""))
        #expect(!VerificationCodeText.isComplete("123"))
        for code in ["1234", "123456", "12345678"] { #expect(VerificationCodeText.isComplete(code)) }
        #expect(VerificationCodeText.clean(String(repeating: "1", count: 40)).count == 10)
    }
}
