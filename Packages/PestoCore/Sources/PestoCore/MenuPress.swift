import Foundation

/// Clicking a button whose menu is open closes the menu. The mouse-down closes it, and the button acts on the same
/// click's mouse-up, so without this rule the menu opened again at once.
///
/// Times are seconds since the Mac started, as events carry them.
public struct MenuPress: Equatable {
    private var closedAt: [String: TimeInterval] = [:]
    private var press: TimeInterval?

    public init() {}

    /// The left button went down.
    public mutating func pressed(at time: TimeInterval) { press = time }

    /// `menu` closed, however it was closed.
    public mutating func closed(_ menu: String, at time: TimeInterval) { closedAt[menu] = time }

    /// Whether the click under way is the one that closed `menu`, so its button leaves it closed.
    /// `byClick` is false for a shortcut or VoiceOver, which always mean a new press.
    ///
    /// The mouse-down that closed a menu often never reaches the app, for the menu keeps it. The last one seen is then
    /// the click that opened the menu, which is older than its closing too.
    public func staysClosed(_ menu: String, byClick: Bool) -> Bool {
        guard byClick, let closed = closedAt[menu] else { return false }
        return press.map { $0 <= closed } ?? true
    }
}
