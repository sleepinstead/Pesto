import HashCore
import Testing

/// A link dragged from another app onto a Hash window brings Hash forward in the cases Arc does (bug-1332): a drop that opens
/// a new tab in a window with no page does, a drop a page takes doesn't. Hash 0.1.67 had both the other way round.
struct LinkDropActivationTests {
    @Test(.bug(id: "bug-1332"))
    func fromAnotherAppAsArc() {
        #expect(LinkDropActivation.bringsHashForward(.emptyWindow, hashIsActive: false))
        #expect(!LinkDropActivation.bringsHashForward(.page, hashIsActive: false))
        #expect(!LinkDropActivation.bringsHashForward(.split, hashIsActive: false))
        #expect(LinkDropActivation.refusesActivationWhilePageTakesIt(hashIsActive: false))
    }

    /// A drag inside Hash (a link from one window's page to another's) leaves Hash in front: nothing is refused.
    @Test(.bug(id: "bug-1332"), arguments: [LinkDropActivation.Target.emptyWindow, .page, .split])
    func insideHashNothingChanges(_ target: LinkDropActivation.Target) {
        #expect(LinkDropActivation.bringsHashForward(target, hashIsActive: true))
        #expect(!LinkDropActivation.refusesActivationWhilePageTakesIt(hashIsActive: true))
    }
}
