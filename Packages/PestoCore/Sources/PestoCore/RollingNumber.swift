/// A number whose digits roll to the next one, as a counter's do: a digit that changes turns through those between, up for a
/// bigger number and down for a smaller one, and the others stand still.
public struct RollingNumber: Equatable, Sendable {
    public struct Place: Equatable, Sendable {
        /// Which digit shows: 3.5 is half way from 3 to 4, and 12 is a 2 that has gone round once.
        public var position: Double
        /// How much there is of a place only one of the numbers has.
        public var presence: Double

        /// The two digits in sight, each with how many places it stands below the middle.
        public var digits: [(digit: Int, below: Double)] {
            let first = Int(position.rounded(.down))
            return [first, first + 1].map { (($0 % 10 + 10) % 10, Double($0) - position) }
        }
    }

    public let value: Int
    /// From the last digit to the first.
    private let from: [Place], to: [Place]

    public init(_ value: Int) {
        self.value = value
        to = Self.digits(value).map { Place(position: Double($0), presence: 1) }
        from = to
    }

    private init(_ value: Int, from: [Place], to: [Place]) { (self.value, self.from, self.to) = (value, from, to) }

    private static func digits(_ value: Int) -> [Int] { String(max(0, value)).reversed().compactMap(\.wholeNumberValue) }

    /// From the last digit to the first, `way` of the roll done.
    public func places(_ way: Double) -> [Place] {
        zip(from, to).map { Place(position: $0.position + ($1.position - $0.position) * way, presence: $0.presence + ($1.presence - $0.presence) * way) }
    }

    /// On to `new` from where the digits are, `way` of the last roll done.
    public func rolled(to new: Int, _ way: Double) -> RollingNumber {
        let goal = Self.digits(new), rises = new >= value
        var from = places(way), to: [Place] = []
        while let last = from.last, last.presence <= 0, from.count > goal.count { from.removeLast() }
        // A new first digit rolls in from nothing, one that goes rolls out to it.
        while from.count < goal.count { from.append(Place(position: 0, presence: 0)) }
        for (i, place) in from.enumerated() {
            let digit = Double(i < goal.count ? goal[i] : 0), turns = (place.position - digit) / 10
            // The next such digit that way. One it has just left is nearer than all the way round.
            let up = digit + 10 * turns.rounded(.up), down = digit + 10 * turns.rounded(.down)
            let next = rises ? (up - place.position > 9 ? down : up) : (place.position - down > 9 ? up : down)
            to.append(Place(position: next, presence: i < goal.count ? 1 : 0))
        }
        return RollingNumber(new, from: from, to: to)
    }
}
