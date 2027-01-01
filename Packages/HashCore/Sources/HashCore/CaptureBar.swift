import CoreGraphics
import Foundation

/// The ways to take a page, as Capture's stickers offer them.
public enum CaptureMode: String, CaseIterable, Sendable {
    case area, page, full

    public var title: String {
        switch self {
        case .area: return "Selected Area"
        case .page: return "Visible Page"
        case .full: return "Full Page"
        }
    }
    /// 1, 2 and 3 take them.
    public var key: String { String(Self.allCases.firstIndex(of: self)! + 1) }
    /// By the key's place too: a French keyboard types "&" on the 1.
    public static func forKey(_ press: KeyChord.Press) -> CaptureMode? {
        guard KeyChord.Modifiers(rawValue: press.modifiers).isDisjoint(with: [.command, .control, .option]) else { return nil }
        let key = KeyChord.digitKeyCode[press.keyCode] ?? press.characters
        return allCases.first { $0.key == key }
    }

    /// ← and →, round the ends.
    public func next(_ by: Int) -> CaptureMode {
        let all = Self.allCases, i = all.firstIndex(of: self)!
        return all[(i + by + all.count) % all.count]
    }
}

/// Capture's one surface at the page's bottom: the stickers, then a hint or the buttons for what was taken.
public enum CaptureBar {
    public enum Action: String, CaseIterable, Sendable {
        case copy, save, message, edit, retake

        var chord: KeyChord {
            let key: String
            switch self {
            case .copy: key = "c"
            case .save: key = "s"
            case .message: return KeyChord(key: "m", modifiers: KeyChord.Modifiers([.command, .shift]).rawValue)
            case .edit: key = "e"
            case .retake: key = "r"
            }
            return KeyChord(key: key, modifiers: KeyChord.Modifiers.command.rawValue)
        }
    }

    public struct Button: Equatable, Sendable {
        public let action: Action, title: String
        public var key: String { action.chord.display }
    }

    public static let hint = "Drag an area, or click a part of the page"
    public static let dragHint = "Drag an area"
    public static let working = "Taking the full page"

    /// What to do with the picture, then what to change about it. `asks`: Settings has downloads ask where to go.
    public static func buttons(asks: Bool, canEdit: Bool = true) -> [[Button]] {
        [[Button(action: .copy, title: "Copy"), Button(action: .save, title: asks ? "Save…" : "Save"),
          Button(action: .message, title: "Send via iMessage…")],
         (canEdit ? [Button(action: .edit, title: "Edit")] : []) + [Button(action: .retake, title: "Retake")]]
    }

    /// What a key does with a picture taken: Return copies as the button in ink does. `typable`: KeyChord.match.
    public static func action(for press: KeyChord.Press, typable: (String) -> Bool) -> Action? {
        if ["\r", "\u{3}"].contains(press.characters), KeyChord.Modifiers(rawValue: press.modifiers).isDisjoint(with: [.shift, .control, .option, .command]) {
            return .copy
        }
        return KeyChord.first(in: Action.allCases, chords: { [$0.chord] }, press: press, typable: typable)
    }

    // MARK: Layout

    public static let padding: CGFloat = 8, gap: CGFloat = 6, corner: CGFloat = 16
    /// The line between the two groups, with what is free beside it.
    public static let divider: CGFloat = 7
    /// Under it, to the page's edge.
    public static let bottom: CGFloat = 18
    public static let sticker = CGSize(width: 118, height: 112), stickerGap: CGFloat = 2
    /// Free at each side of a narrow page.
    static let side: CGFloat = 12

    public static func stickers(in width: CGFloat) -> CGSize {
        let room = (width - 2 * (side + padding) - 2 * stickerGap) / 3
        return CGSize(width: max(84, min(sticker.width, room)), height: sticker.height)
    }

    public struct Layout: Equatable, Sendable {
        public var size: CGSize
        /// Each group's buttons, from the surface's top left.
        public var frames: [[CGRect]]
        /// Nil where the groups stand on a line each.
        public var divider: CGRect?
        public var showsKeys: Bool
    }

    /// One line with the keys, one without them, or a line for each group: the first that fits a page `width` wide.
    public static func layout(_ widths: [[CGFloat]], plain: [[CGFloat]], height: CGFloat, in width: CGFloat) -> Layout {
        let most = width - 2 * side
        for (keys, widths) in [(true, widths), (false, plain)] {
            let line = oneLine(widths, height: height, keys: keys)
            if line.size.width <= most { return line }
        }
        let rows = plain.map { row in row.reduce(0, +) + gap * CGFloat(max(0, row.count - 1)) }, inner = rows.max() ?? 0
        let frames = plain.enumerated().map { i, row in
            place(row, x: padding + (inner - rows[i]) / 2, y: padding + CGFloat(i) * (height + gap), height: height)
        }
        return Layout(size: CGSize(width: inner + 2 * padding, height: 2 * padding + 2 * height + gap), frames: frames, divider: nil, showsKeys: false)
    }

    private static func oneLine(_ widths: [[CGFloat]], height: CGFloat, keys: Bool) -> Layout {
        let first = place(widths[0], x: padding, y: padding, height: height)
        let line = CGRect(x: (first.last?.maxX ?? padding) + gap + divider / 2 - 0.5, y: padding + 7, width: 1, height: height - 14)
        let second = place(widths[1], x: line.maxX + divider / 2 - 0.5 + gap, y: padding, height: height)
        return Layout(size: CGSize(width: (second.last?.maxX ?? line.maxX) + padding, height: height + 2 * padding), frames: [first, second], divider: line, showsKeys: keys)
    }

    private static func place(_ widths: [CGFloat], x: CGFloat, y: CGFloat, height: CGFloat) -> [CGRect] {
        var x = x
        return widths.map { w in
            defer { x += w + gap }
            return CGRect(x: x, y: y, width: w, height: height)
        }
    }
}
