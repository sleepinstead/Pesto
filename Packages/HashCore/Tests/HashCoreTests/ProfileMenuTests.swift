import Foundation
import HashCore
import Testing

@Suite struct ProfileMenuTests {
    private let work = UUID(), school = UUID()

    @Test func everyProfileIsThereAndTheOpenOneIsTicked() {
        let rows = ProfileMenu.rows(profiles: [(nil, "Default"), (work, "Work"), (school, "School")], open: work)
        #expect(rows == [
            .profile(id: nil, name: "Default", isOpen: false, shortcut: "profile1"),
            .profile(id: work, name: "Work", isOpen: true, shortcut: "profile2"),
            .profile(id: school, name: "School", isOpen: false, shortcut: "profile3"),
            .separator,
            .command(action: "newProfile", title: "New Profile…", symbol: "plus"),
            .command(action: "manageProfiles", title: "Manage Profiles", symbol: "gearshape"),
        ])
    }

    @Test func onlyTheFirstNineHaveAShortcut() {
        let many = (0..<11).map { (id: Optional(UUID()), name: "\($0)") }
        let keys = ProfileMenu.rows(profiles: many, open: nil).compactMap { row -> String?? in
            if case .profile(_, _, _, let shortcut) = row { return .some(shortcut) }
            return nil
        }
        #expect(keys == (1...9).map { "profile\($0)" } + [nil, nil])
    }

    @Test func theBadgeHasTheNamesFirstLetter() {
        #expect(ProfileMenu.letter("work") == "W")
        #expect(ProfileMenu.letter("  «école»") == "É")
        #expect(ProfileMenu.letter("2nd job") == "2")
        #expect(ProfileMenu.letter("🎧") == "•" && ProfileMenu.letter("") == "•")
    }
}
