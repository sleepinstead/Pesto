import Foundation

/// The code typed or offered in "Fill verification code?".
public enum VerificationCodeText {
    /// How many boxes wait for it; a longer code gets more.
    public static let usual = 6
    /// The shortest and longest code a site sends.
    static let length = 4...10

    /// Without the spaces and dashes a message sets between its digits.
    public static func clean(_ text: String) -> String { String(text.filter { $0.isLetter || $0.isNumber }.prefix(length.upperBound)) }
    public static func isComplete(_ code: String) -> Bool { code.count >= length.lowerBound }
}
