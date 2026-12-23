import CoreGraphics
import Foundation

/// The menu beside a capture: the capture's actions, then Edit (the image editor, bug-851, CaptureEditorLayout) and Retake.
public enum CaptureMenuLayout {
    public enum Item: Equatable, Sendable {
        case copy, save, message, edit, retake
    }

    public struct Row: Equatable, Sendable {
        public var item: Item
        public var title: String
        public init(_ item: Item, _ title: String) { (self.item, self.title) = (item, title) }
    }

    public static let width: CGFloat = 230
    /// Above the first row and under the last.
    public static let edge: CGFloat = 5.5
    public static let rowHeight: CGFloat = 34
    public static let sectionGap: CGFloat = 9

    /// The rows, in order: what to do with the capture, then what to change about it.
    public static let sections: [[Row]] = [
        [Row(.copy, "Copy"), Row(.save, "Save…"), Row(.message, "Send via iMessage…")],
        [Row(.edit, "Edit"), Row(.retake, "Retake")],
    ]

    public static func height(_ sections: [[Row]]) -> CGFloat {
        let rows = sections.reduce(0) { $0 + $1.count }
        return 2 * edge + CGFloat(rows) * rowHeight + CGFloat(max(0, sections.count - 1)) * sectionGap
    }

}

/// The capture menu's colours: ARC_Capture.bundle's named colours (Arc 1.174.3 Assets.car), each with a light value and
/// a dark one, so Arc's CapturedImageActionsView follows the Mac's appearance (bug-822; the 17 Nov measurement of the dark
/// menu ran in Dark mode). Background, TextColor, ButtonText (the glyphs, at Pesto's measured 30 %), TextFieldBackground
/// and SeeMoreEaselTextColor (the field's prompt); the picked row is HoveredAndKeyboardSelectedBackground, the same blue in
/// both, under TextColorForSelectedCells. The dividers have no asset: white 7 % on the dark menu, black 7 % on the light.
public struct CaptureMenuTones: Equatable, Sendable {
    public struct Ink: Equatable, Sendable {
        public var rgb: RGB
        public var alpha: Double
        public init(_ rgb: RGB, _ alpha: Double = 1) { (self.rgb, self.alpha) = (rgb, alpha) }
    }

    public var fill: Ink
    /// Row titles and the field's typed text.
    public var text: Ink
    public var icon: Ink
    public var divider: Ink
    /// The "Send To…" field's box.
    public var field: Ink
    /// Its "Send To…" prompt.
    public var prompt: Ink
    /// The row the pointer or the arrow keys are on, and its title.
    public var hover: Ink
    public var hoverText: Ink

    /// `dark`: the Mac's appearance where the menu shows.
    public init(dark: Bool) {
        let ink: RGB = dark ? .white : .black
        fill = dark ? Ink(RGB(0.071, 0.059, 0.18)) : Ink(.white)
        text = Ink(ink, dark ? 0.9 : 1)
        icon = Ink(ink, 0.3)
        divider = Ink(ink, 0.07)
        field = Ink(ink, 0.07)
        prompt = Ink(ink, 0.45)
        hover = Ink(RGB(0.161, 0.18, 0.757))
        hoverText = Ink(.white, 0.95)
    }
}
