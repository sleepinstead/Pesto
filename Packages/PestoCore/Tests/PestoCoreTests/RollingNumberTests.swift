import Testing
@testable import PestoCore

struct RollingNumberTests {
    /// What it reads, first digit first.
    private func reads(_ number: RollingNumber, _ way: Double = 1) -> String {
        number.places(way).reversed().filter { $0.presence > 0 }.map { String($0.digits[0].digit) }.joined()
    }

    @Test func itEndsAtEveryZoomLevel() {
        let levels = [100, 110, 125, 150, 175, 200, 250, 300, 400, 500, 400, 100, 90, 80, 75, 67, 50, 33, 25, 100, 5, 0, 10]
        var number = RollingNumber(100)
        for level in levels {
            number = number.rolled(to: level, 1)
            #expect(reads(number) == "\(level)" && number.value == level)
            #expect(number.places(1).allSatisfy { $0.presence == 0 || $0.digits[0].below == 0 })
        }
    }

    /// 110 to 125: the 1 stands still, the next goes up one and the last up five.
    @Test func onlyWhatChangesRolls() {
        let up = RollingNumber(110).rolled(to: 125, 1), middle = up.places(0.5)
        #expect(up.places(0) == RollingNumber(110).places(1))
        #expect(middle.map(\.position) == [2.5, 1.5, 1])
        #expect(up.rolled(to: 110, 1).places(0.5).map(\.position) == [2.5, 1.5, 1])
    }

    /// Up for a bigger number, past the 9 too.
    @Test func itRollsTheWayTheNumberGoes() {
        #expect(RollingNumber(175).rolled(to: 200, 1).places(1).map(\.position) == [10, 10, 2])
        #expect(RollingNumber(200).rolled(to: 175, 1).places(1).map(\.position) == [-5, -3, 1])
        let digits = RollingNumber.Place(position: -0.25, presence: 1).digits
        #expect(digits.map(\.digit) == [9, 0] && digits.map(\.below) == [-0.75, 0.25])
    }

    @Test func aFirstDigitRollsInAndOut() {
        let hundred = RollingNumber(90).rolled(to: 100, 1), ninety = RollingNumber(100).rolled(to: 90, 1)
        #expect(hundred.places(0.5)[2] == .init(position: 0.5, presence: 0.5) && hundred.places(1).count == 3)
        #expect(ninety.places(0.5)[2] == .init(position: 0.5, presence: 0.5))
        #expect(ninety.rolled(to: 80, 1).places(1).count == 2)
    }

    /// Zooming on before it has settled goes on from where the digits are, and back takes the short way.
    @Test func anInterruptedRollGoesOn() {
        let half = RollingNumber(110).rolled(to: 125, 0.5), first = RollingNumber(110).rolled(to: 125, 1)
        #expect(half.places(0) == RollingNumber(110).places(1))
        let on = first.rolled(to: 150, 0.5)
        #expect(on.places(0) == first.places(0.5) && reads(on) == "150")
        #expect(first.rolled(to: 110, 0.5).places(1).map(\.position) == [0, 1, 1])
    }
}
