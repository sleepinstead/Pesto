import CoreGraphics
import Testing
@testable import PestoCore

@Suite struct ListPanelLayoutTests {
    /// Dia's search menu with five open tabs and Show All, five closed ones with Window and Show More, and three links
    /// is 334 by 709.6 points, its rows' middles where the screenshot has them.
    @Test func theSearchMenuIsAsTallAsDias() {
        typealias L = ListPanelLayout
        #expect(abs(L.height(lists: [6, 7], tail: 3) - 709.6) < 1.5)
        let firstRow = L.search + L.heading + L.row / 2
        #expect(abs(firstRow - 93.2) < 1)
        #expect(abs(L.search + L.headingCenter - 65.4) < 1.5)
        let secondList = L.search + L.heading + 6 * L.row + L.heading + L.row / 2
        #expect(abs(secondList - 341.5) < 1)
    }
}
