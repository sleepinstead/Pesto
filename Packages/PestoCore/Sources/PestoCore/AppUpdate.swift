import Foundation

/// A release's number, `1.2.3` or `1.2.3-beta.1`, with or without the tag's `v`. Ordered as Semantic Versioning has it.
public struct AppVersion: Comparable, Sendable, CustomStringConvertible {
    public let numbers: [Int]
    /// `beta`, `1` in `1.2.3-beta.1`; empty for a finished release.
    public let beta: [String]

    public init?(_ text: String) {
        var text = text.trimmingCharacters(in: .whitespaces)
        if text.first == "v" || text.first == "V" { text.removeFirst() }
        text = String(text.prefix { $0 != "+" })
        let parts = text.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let numbers = parts[0].split(separator: ".", omittingEmptySubsequences: false).map { n in
            n.allSatisfy { $0.isASCII && $0.isNumber } ? Int(n) : nil
        }
        guard (1...4).contains(numbers.count), !numbers.contains(nil) else { return nil }
        self.numbers = numbers.compactMap { $0 }
        beta = parts.count == 2 ? parts[1].split(separator: ".").map(String.init) : []
        if parts.count == 2, beta.isEmpty { return nil }
    }

    public var description: String {
        numbers.map(String.init).joined(separator: ".") + (beta.isEmpty ? "" : "-" + beta.joined(separator: "."))
    }

    public static func == (a: Self, b: Self) -> Bool { !(a < b) && !(b < a) }

    public static func < (a: Self, b: Self) -> Bool {
        for i in 0..<max(a.numbers.count, b.numbers.count) {
            let x = i < a.numbers.count ? a.numbers[i] : 0, y = i < b.numbers.count ? b.numbers[i] : 0
            if x != y { return x < y }
        }
        if a.beta.isEmpty || b.beta.isEmpty { return !a.beta.isEmpty && b.beta.isEmpty }
        for (x, y) in zip(a.beta, b.beta) where x != y {
            switch (Int(x), Int(y)) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return x < y
            }
        }
        return a.beta.count < b.beta.count
    }
}

/// A Pesto release on GitHub that this Mac can install.
public struct AppRelease: Equatable, Sendable {
    public let version: AppVersion
    /// What changed, a line each, without Markdown.
    public let notes: [String]
    /// The release's page.
    public let page: URL
    /// The zip `scripts/package.sh` makes.
    public let download: URL
    /// GitHub's own checksum of the zip, in lowercase hex.
    public let sha256: String
}

/// Pesto's updates: releases published on GitHub, looked up without an account and without sending anything about this copy.
public enum AppUpdate {
    public static let repository = "sleepinstead/Pesto"
    public static let feed = URL(string: "https://api.github.com/repos/\(repository)/releases?per_page=20")!
    public static let releasesPage = "https://github.com/\(repository)/releases"
    /// How often Pesto looks by itself.
    public static let interval: TimeInterval = 24 * 60 * 60

    /// Whether it is time to look again. A clock set back doesn't stop the checks.
    public static func isDue(last: Date?, now: Date) -> Bool {
        guard let last else { return true }
        return now.timeIntervalSince(last) >= interval || last > now
    }

    /// The newest release after `running` in GitHub's answer; nil when there is none. Drafts, releases without a zip and
    /// checksum, and, unless `betas`, betas are passed over. Throws for an answer that isn't a list of releases.
    public static func newest(in answer: Data, after running: AppVersion, betas: Bool, host: String = "github.com") throws -> AppRelease? {
        try JSONDecoder().decode([Entry].self, from: answer).compactMap { entry -> AppRelease? in
            guard !entry.draft, let version = AppVersion(entry.tag_name), version > running,
                  betas || (!entry.prerelease && version.beta.isEmpty),
                  let page = URL(string: entry.html_url), page.host == host,
                  let zip = entry.assets.first(where: { $0.name.lowercased().hasPrefix("pesto") && $0.name.lowercased().hasSuffix(".zip") }),
                  let download = URL(string: zip.browser_download_url), download.host == host,
                  download.scheme == "https" || host != "github.com",
                  let sha256 = checksum(zip.digest) else { return nil }
            return AppRelease(version: version, notes: notes(entry.body ?? ""), page: page, download: download, sha256: sha256)
        }.max { $0.version < $1.version }
    }

    /// Run by /bin/sh once Pesto has quit, so no running copy loses its files: the app at `$1` makes way for the one at `$2`,
    /// and comes back if the new one can't be put there.
    public static let swap = """
        if [ -d "$2" ] && [ -d "$1" ]; then
          rm -rf "$1.previous"
          if mv "$1" "$1.previous"; then
            mv "$2" "$1" || mv "$1.previous" "$1"
            if [ -d "$1" ]; then rm -rf "$1.previous"; fi
          fi
        fi
        """

    /// GitHub writes `sha256:<hex>`.
    static func checksum(_ digest: String?) -> String? {
        guard let digest, digest.hasPrefix("sha256:") else { return nil }
        let hex = digest.dropFirst(7).lowercased()
        return hex.count == 64 && hex.allSatisfy(\.isHexDigit) ? String(hex) : nil
    }

    /// The list items of a release's text, or its paragraphs when it has none.
    static func notes(_ markdown: String) -> [String] {
        let lines = markdown.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") && !$0.hasPrefix("<!--") && !$0.hasPrefix("---") }
        let bullets = lines.filter { $0.hasPrefix("- ") || $0.hasPrefix("* ") }.map { String($0.dropFirst(2)) }
        return (bullets.isEmpty ? lines : bullets).map(plain).filter { !$0.isEmpty }
    }

    /// The lines the dialog has room for, and how many it leaves out.
    public static func shownNotes(_ notes: [String], limit: Int = 6) -> [String] {
        guard notes.count > limit else { return notes }
        return notes.prefix(limit - 1) + ["And \(notes.count - limit + 1) more changes"]
    }

    private static func plain(_ line: String) -> String {
        line.replacingOccurrences(of: #"!?\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"\*\*|__|`"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    private struct Entry: Decodable {
        let tag_name: String
        let html_url: String
        let draft: Bool
        let prerelease: Bool
        let body: String?
        let assets: [Asset]
    }

    private struct Asset: Decodable {
        let name: String
        let browser_download_url: String
        let digest: String?
    }
}

/// Where the updater is.
public enum AppUpdateState: Equatable, Sendable {
    case idle, checking
    case available(AppRelease)
    /// Percent of the zip that is here.
    case downloading(AppRelease, Int)
    /// Downloaded and checked: it takes this copy's place once Pesto quits.
    case ready(AppRelease)

    public var release: AppRelease? {
        switch self {
        case .idle, .checking: return nil
        case .available(let r), .downloading(let r, _), .ready(let r): return r
        }
    }

    /// Whether the daily look goes ahead: also with an update waiting, as a newer one may be out or that one taken back.
    public var looksAgain: Bool {
        switch self {
        case .idle, .available: return true
        case .checking, .downloading, .ready: return false
        }
    }

    /// After a download that came to nothing. A file that wasn't the listed one: what GitHub said is forgotten, so the next
    /// press asks again and a corrected release installs.
    public static func failed(_ release: AppRelease, wrongFile: Bool) -> AppUpdateState { wrongFile ? .idle : .available(release) }

    public var isBusy: Bool {
        switch self {
        case .checking, .downloading: return true
        case .idle, .available, .ready: return false
        }
    }

    /// Settings ▸ General ▸ Updates: what the row reads.
    public func status(running: String, last: Date?, now: Date, calendar: Calendar = .current) -> String {
        guard case .idle = self else { return step }
        return "\(running) · \(Self.checked(last, now: now, calendar: calendar))"
    }

    private var step: String {
        switch self {
        case .checking: return "Checking…"
        case .available(let r): return "\(r.version) is available"
        case .downloading(_, let percent): return "Downloading… \(percent)%"
        case .ready(let r): return "\(r.version) is ready"
        case .idle: return ""
        }
    }

    private static func checked(_ last: Date?, now: Date, calendar: Calendar) -> String {
        guard let last else { return "Not checked yet" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: now)).day ?? 0
        return days == 1 ? "Checked yesterday" : days > 1 ? "Checked \(days) days ago" : "Checked today"
    }

    public var button: String {
        switch self {
        case .available: return "Update…"
        case .ready: return "Restart"
        case .idle, .checking, .downloading: return "Check Now"
        }
    }
}
