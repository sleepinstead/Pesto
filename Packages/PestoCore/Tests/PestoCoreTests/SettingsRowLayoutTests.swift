import CoreGraphics
import PestoCore
import Testing

/// Settings ▸ Appearance ▸ Theme and the other rows with pictures: the title and the line under it stood beside the pictures' lower
/// edge, level with nothing.
struct SettingsRowLayoutTests {
    @Test(.bug(id: "bug-2298"))
    func wordsAreLevelWithThePictures() {
        // An 88 pt row: the pictures stand from 7 to 61, their names under them.
        #expect(SettingsRowLayout.middle(row: 88, words: 32, pictures: true) == 34)
        #expect(SettingsRowLayout.middle(row: 88, words: 18, pictures: true) == 34, "a title alone too")
    }

    @Test func otherRowsKeepTheirWordsInTheMiddle() {
        #expect(SettingsRowLayout.middle(row: 46, words: 32, pictures: false) == 23)
    }

    @Test func longHelpStaysInItsRow() {
        for words in stride(from: CGFloat(18), through: 116, by: 14) {
            let row = max(88, 14 + words), middle = SettingsRowLayout.middle(row: row, words: words, pictures: true)
            #expect(middle - words / 2 >= 7 && middle + words / 2 <= row - 7, "\(words)")
        }
    }
}
