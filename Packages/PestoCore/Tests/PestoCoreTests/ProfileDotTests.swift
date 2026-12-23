import Foundation
import PestoCore
import Testing

struct ProfileDotTests {
    @Test func eachProfileHasItsOwnColourUntilTheyRunOut() {
        let ids = (0..<8).map { _ in UUID() }
        let grey = ProfileDot.color(nil, among: ids)
        let dots = ids.map { ProfileDot.color($0, among: ids) }
        #expect(!dots.contains(grey))
        #expect(Set(dots.prefix(7).map { "\($0)" }).count == 7)
        #expect(dots[7] == dots[0])
        // One that was deleted while the list was up.
        #expect(ProfileDot.color(UUID(), among: ids) == grey)
    }
}
