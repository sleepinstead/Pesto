import Foundation

/// Whether a tooltip that has waited out its delay may show now (bug-1732, from bug-942). The pointer resting on a control
/// starts the wait; by the time it ends another window can be over the control (a screen capture tool's, another app's)
/// or Pesto can have lost the focus. Arc checks again right before showing; so does Pesto.
public enum TooltipGate {
    /// - pointerOnControl: the pointer is still in the control's area and not on a view drawn over it.
    /// - ownWindowFrontmost: the frontmost window under the pointer is one of Pesto's, not another app's (a capture tool's
    ///   overlay, a window brought over Pesto). Within Pesto's windows the control's own check sees what is drawn over it.
    /// - activeWhenWaitBegan, activeNow: whether Pesto was the active app when the wait began, and is now. A tip that
    ///   started waiting while Pesto was in the background may still show there, as before.
    public static func mayShow(pointerOnControl: Bool, ownWindowFrontmost: Bool, activeWhenWaitBegan: Bool, activeNow: Bool) -> Bool {
        pointerOnControl && ownWindowFrontmost && (activeNow || !activeWhenWaitBegan)
    }
}
