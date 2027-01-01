import Foundation

/// Each profile has one list of tabs: its favorites, its pinned tabs and folders, and today's. The sidebar's file keeps a
/// list as a `Space` record. Nothing in Hash makes a second one for a profile, but a file can hold one (two Macs that
/// sync, each with a Default of its own), and tabs in a list nothing opens would be out of reach.
public enum ProfileTabLists {
    public struct List: Equatable, Sendable {
        public let id: UUID
        /// nil is Default.
        public let profileID: UUID?
        public let createdAt: Date

        public init(id: UUID, profileID: UUID?, createdAt: Date) {
            (self.id, self.profileID, self.createdAt) = (id, profileID, createdAt)
        }
    }

    public struct Merge: Equatable, Sendable {
        /// The list that goes, and the one its tabs move to.
        public let from, into: UUID
        public init(from: UUID, into: UUID) { (self.from, self.into) = (from, into) }
    }

    public struct Plan: Equatable, Sendable {
        /// The lists that stay, in the profiles' order.
        public let order: [UUID]
        public let merges: [Merge]
        /// Profiles that have no list yet; Default is nil.
        public let missing: [UUID?]
    }

    /// The oldest list of a profile stays, whatever the order in the file, so two Macs keep the same one. A list on a
    /// profile that is gone counts as Default's.
    public static func plan(_ lists: [List], profiles: [UUID]) -> Plan {
        let known = Set(profiles)
        let owned = Dictionary(grouping: lists) { list in list.profileID.flatMap { known.contains($0) ? $0 : nil } }
        var order: [UUID] = [], merges: [Merge] = [], missing: [UUID?] = []
        for profile in [nil] + profiles.map(Optional.some) {
            let mine = (owned[profile] ?? []).sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
            guard let kept = mine.first else { missing.append(profile); continue }
            order.append(kept.id)
            merges += mine.dropFirst().map { Merge(from: $0.id, into: kept.id) }
        }
        return Plan(order: order, merges: merges, missing: missing)
    }
}
