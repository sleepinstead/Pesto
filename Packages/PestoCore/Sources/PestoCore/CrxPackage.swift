/// A file picked in Settings ▸ Extensions ▸ Install from .crx File… (bug-1065): what its header says it is, before Pesto hands
/// it to Chrome's own installer (which checks the signature). A .crx starts with "Cr24" and a little-endian format version;
/// Chrome installs only version 3 (CRX3) and says "CRX_HEADER_INVALID" for the older version 2.
public enum CrxPackage {
    public enum Check: Equatable, Sendable {
        case crx3
        case olderFormat(version: UInt32)
        case notAPackage
    }

    public static func check(header: [UInt8]) -> Check {
        guard header.count >= 8, Array(header[0..<4]) == Array("Cr24".utf8) else { return .notAPackage }
        let version = UInt32(header[4]) | UInt32(header[5]) << 8 | UInt32(header[6]) << 16 | UInt32(header[7]) << 24
        return version == 3 ? .crx3 : .olderFormat(version: version)
    }

    /// Where the zip in a version 3 package starts: after "Cr24", the version, and a signed header as long as the next four
    /// bytes say.
    public static func archiveStart(header: [UInt8]) -> Int? {
        guard header.count >= 12, check(header: header) == .crx3 else { return nil }
        return 12 + (8..<12).reduce(0) { $0 | Int(header[$1]) << (8 * ($1 - 8)) }
    }

    /// What Settings says instead of installing; nil for a package Chrome can take.
    public static func message(_ check: Check) -> String? {
        switch check {
        case .crx3: return nil
        case .olderFormat(let v):
            return "This .crx is in an older format (version \(v)) that Chrome no longer installs. Get a current build of the extension."
        case .notAPackage: return "That file isn't a Chrome extension package (.crx)."
        }
    }
}
