import PestoCore
import Testing

/// A link dragged from another app onto a Pesto window brings Pesto forward in the cases Arc does (bug-1332): a drop that opens
/// a new tab in a window with no page does, a drop a page takes doesn't. Pesto 0.1.67 had both the other way round.
struct LinkDropActivationTests {
    @Test(.bug(id: "bug-1332"))
    func fromAnotherAppAsArc() {
        #expect(LinkDropActivation.bringsPestoForward(.emptyWindow, pestoIsActive: false))
        #expect(!LinkDropActivation.bringsPestoForward(.page, pestoIsActive: false))
        #expect(!LinkDropActivation.bringsPestoForward(.split, pestoIsActive: false))
        #expect(LinkDropActivation.refusesActivationWhilePageTakesIt(pestoIsActive: false))
    }

    /// A drag inside Pesto (a link from one window's page to another's) leaves Pesto in front: nothing is refused.
    @Test(.bug(id: "bug-1332"), arguments: [LinkDropActivation.Target.emptyWindow, .page, .split])
    func insidePestoNothingChanges(_ target: LinkDropActivation.Target) {
        #expect(LinkDropActivation.bringsPestoForward(target, pestoIsActive: true))
        #expect(!LinkDropActivation.refusesActivationWhilePageTakesIt(pestoIsActive: true))
    }
}
