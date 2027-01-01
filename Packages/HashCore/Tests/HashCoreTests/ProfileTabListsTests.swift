import Foundation
import HashCore
import Testing

@Suite struct ProfileTabListsTests {
    private let work = UUID(), school = UUID()

    private func list(_ profile: UUID?, at seconds: Double, id: UUID = UUID()) -> ProfileTabLists.List {
        .init(id: id, profileID: profile, createdAt: Date(timeIntervalSince1970: seconds))
    }

    @Test func oneListForEachProfileChangesNothing() {
        let a = list(nil, at: 5), b = list(work, at: 1)
        let plan = ProfileTabLists.plan([b, a], profiles: [work])
        #expect(plan.order == [a.id, b.id], "Default first, then the profiles in their order")
        #expect(plan.merges.isEmpty && plan.missing.isEmpty)
    }

    /// Two Macs that sync each bring a Default. Both must keep the same list, whichever order the file has them in.
    @Test func theOldestListTakesTheOthersIn() {
        let old = list(nil, at: 1), new = list(nil, at: 2)
        for lists in [[old, new], [new, old]] {
            let plan = ProfileTabLists.plan(lists, profiles: [])
            #expect(plan.order == [old.id] && plan.merges == [.init(from: new.id, into: old.id)])
        }
        let x = list(nil, at: 1), y = list(nil, at: 1)
        #expect(ProfileTabLists.plan([x, y], profiles: []) == ProfileTabLists.plan([y, x], profiles: []))
    }

    @Test func aProfileWithoutAListIsNamed() {
        let plan = ProfileTabLists.plan([list(work, at: 1)], profiles: [work, school])
        #expect(plan.missing == [nil, school])
        #expect(ProfileTabLists.plan([], profiles: []).missing == [nil])
    }

    @Test func aListOfAProfileThatIsGoneJoinsDefault() {
        let mine = list(nil, at: 1), lost = list(UUID(), at: 2)
        #expect(ProfileTabLists.plan([mine, lost], profiles: []).merges == [.init(from: lost.id, into: mine.id)])
    }

    @Test func linksFollowAListThatMerged() {
        let old = UUID(), new = UUID(), other = UUID()
        var settings = AppSettings()
        settings.defaultLinkDestination = .littleWindow(space: old)
        settings.linkRoutes = [LinkRoute(text: "a.com", destination: .space(old)), LinkRoute(text: "b.com", destination: .space(other)),
                               LinkRoute(text: "c.com", destination: .mostRecentSpace)]
        let moved = settings.sendingLinks(from: old, to: new)
        #expect(moved.defaultLinkDestination == .littleWindow(space: new))
        #expect(moved.linkRoutes.map(\.destination) == [.space(new), .space(other), .mostRecentSpace])
    }
}
