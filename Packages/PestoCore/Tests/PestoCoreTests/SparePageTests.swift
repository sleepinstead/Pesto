import PestoCore
import Foundation
import Testing

/// A page made ahead for the next tab that needs one, so a new tab doesn't wait for its page to be made.
struct SparePageTests {

    @Test func onePerProfile() {
        #expect(SparePage.key(profilePath: nil) == "")
        #expect(SparePage.key(profilePath: "/p/Work") == "/p/Work")
        #expect(SparePage.key(profilePath: "/p/Work") != SparePage.key(profilePath: nil))
    }

    @Test func refillsAfterTheClick() {
        #expect(SparePage.refillDelay >= 1)
    }
}
