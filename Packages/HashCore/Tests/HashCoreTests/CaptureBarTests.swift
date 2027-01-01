import CoreGraphics
import Foundation
import Testing
@testable import HashCore

/// Capture's surface: the three ways to take a page and what to do with the picture.
struct CaptureBarTests {
    @Test func threeStickersOnTheirKeys() {
        #expect(CaptureMode.allCases.map(\.title) == ["Selected Area", "Visible Page", "Full Page"])
        #expect(CaptureMode.allCases.map(\.key) == ["1", "2", "3"])
        #expect(CaptureMode.forKey(press("3", 20)) == .full && CaptureMode.forKey(press("4", 21)) == nil && CaptureMode.forKey(press("a", 0)) == nil)
        #expect(CaptureMode.forKey(press("2", 84)) == .page, "the keypad's too")
        #expect(CaptureMode.forKey(press("&", 18)) == .area, "a French keyboard types & on the 1")
        #expect(CaptureMode.forKey(press("2", 19, .command)) == nil)
        #expect(CaptureMode.full.next(1) == .area && CaptureMode.area.next(-1) == .full && CaptureMode.area.next(1) == .page)
    }

    @Test func copyComesFirstAndSaveSaysWhetherItAsks() {
        let rows = CaptureBar.buttons(asks: false)
        #expect(rows.map { $0.map(\.title) } == [["Copy", "Save", "Send via iMessage…"], ["Edit", "Retake"]])
        #expect(rows.flatMap { $0 }.map(\.key) == ["⌘C", "⌘S", "⇧⌘M", "⌘E", "⌘R"])
        #expect(CaptureBar.buttons(asks: true)[0][1].title == "Save…")
        #expect(CaptureBar.buttons(asks: false, canEdit: false)[1].map(\.action) == [.retake])
    }

    private func press(_ characters: String, _ code: UInt16, _ held: KeyChord.Modifiers = []) -> KeyChord.Press {
        KeyChord.Press(characters: characters, keyCode: code, modifiers: held.rawValue)
    }

    @Test func theKeysDoWhatTheButtonsSay() {
        for button in CaptureBar.buttons(asks: false).flatMap({ $0 }) {
            let key = String(button.key.last!), shift = button.key.hasPrefix("⇧")
            #expect(CaptureBar.action(for: press(shift ? key : key.lowercased(), 200, shift ? [.command, .shift] : .command)) { _ in true } == button.action)
            #expect(CaptureBar.action(for: press(key.lowercased(), 200)) { _ in true } == nil)
        }
        #expect(CaptureBar.action(for: press("\r", 36)) { _ in true } == .copy && CaptureBar.action(for: press("\u{3}", 76)) { _ in true } == .copy)
        #expect(CaptureBar.action(for: press("\r", 36, .shift)) { _ in true } == nil)
        #expect(CaptureBar.action(for: press("m", 46, .command)) { _ in true } == nil, "⌘M still minimises the window")
        #expect(CaptureBar.action(for: press("t", 17, .command)) { _ in true } == nil)
    }

    /// Russian and Greek type their own letters: the key in the letter's place takes its shortcut, as in the menu bar.
    @Test func theKeysWorkOnAKeyboardWithoutLatinLetters() {
        #expect(CaptureBar.action(for: press("с", 8, .command)) { _ in false } == .copy)
        #expect(CaptureBar.action(for: press("Ь", 46, [.command, .shift])) { _ in false } == .message)
    }

    private let widths: [[CGFloat]] = [[76, 74, 190], [68, 86]], plain: [[CGFloat]] = [[56, 54, 140], [48, 62]]

    @Test func oneLineWhereItFits() {
        let l = CaptureBar.layout(widths, plain: plain, height: 34, in: 948)
        #expect(l.showsKeys && l.size.height == 50 && l.divider != nil)
        let all = l.frames.flatMap { $0 }
        #expect(all.first?.minX == 8 && all.last?.maxX == l.size.width - 8)
        for (a, b) in zip(all, all.dropFirst()) { #expect(b.minX - a.maxX >= CaptureBar.gap) }
        #expect(l.frames[0].last!.maxX < l.divider!.minX && l.divider!.maxX < l.frames[1][0].minX)
    }

    @Test func aNarrowPageDropsTheKeysThenTakesTwoLines() {
        let middle = CaptureBar.layout(widths, plain: plain, height: 34, in: 460)
        #expect(!middle.showsKeys && middle.size.height == 50 && middle.size.width <= 436)
        let narrow = CaptureBar.layout(widths, plain: plain, height: 34, in: 320)
        #expect(!narrow.showsKeys && narrow.size.height == 90 && narrow.divider == nil && narrow.size.width <= 296)
        #expect(narrow.frames[1][0].minY > narrow.frames[0][0].maxY)
        #expect(narrow.frames.flatMap { $0 }.allSatisfy { CGRect(origin: .zero, size: narrow.size).contains($0) })
    }

    @Test func stickersNarrowWithThePage() {
        #expect(CaptureBar.stickers(in: 948) == CaptureBar.sticker)
        let small = CaptureBar.stickers(in: 360)
        #expect(small.width < 118 && 3 * small.width + 2 * CaptureBar.stickerGap + 2 * CaptureBar.padding <= 336)
    }
}
