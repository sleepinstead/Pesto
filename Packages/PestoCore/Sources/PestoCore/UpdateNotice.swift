/// What the sidebar's banner says about updates, and when that goes into a toast: the banner sits in the sidebar, so a
/// window with its sidebar hidden would never show it.
public struct UpdateNotice: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// Pesto.app on disk is another build than the one running (InstalledBundle).
        case replaced
        /// A release is out (AppUpdate).
        case available
        case downloading(Int)
        /// It is downloaded and starts with the next launch.
        case ready
    }

    public let kind: Kind
    public let version: String

    /// Whether a click restarts Pesto.
    public var restarts: Bool { kind == .replaced || kind == .ready }

    /// The sidebar's row.
    public var title: String {
        switch kind {
        case .available: return "Update available"
        case .downloading: return "Downloading update"
        case .replaced, .ready: return "Restart to update"
        }
    }

    /// At the row's end.
    public var detail: String {
        if case .downloading(let percent) = kind { return "\(percent)%" }
        return version
    }

    /// The toast where the sidebar is hidden, and its button: what clicking the row does.
    public var toast: ToastMessage { ToastMessage("Pesto \(version)", .pesto, after: restarts ? "is ready" : "") }
    public var button: String { restarts ? "Restart" : "Update" }

    /// What the close button puts away until the next launch: this step of this version.
    public var key: String {
        switch kind {
        case .replaced: return "replaced \(version)"
        case .available: return "available \(version)"
        case .downloading: return "downloading \(version)"
        case .ready: return "ready \(version)"
        }
    }

    /// A copy already replaced on disk comes first: until it restarts, new pages may not open.
    public static func current(replacedBy: String?, update: AppUpdateState, dismissed: Set<String>) -> UpdateNotice? {
        let notice: UpdateNotice?
        if let replacedBy {
            notice = UpdateNotice(kind: .replaced, version: replacedBy)
        } else {
            switch update {
            case .idle, .checking: notice = nil
            case .available(let r): notice = UpdateNotice(kind: .available, version: r.version.description)
            case .downloading(let r, let percent): notice = UpdateNotice(kind: .downloading(percent), version: r.version.description)
            case .ready(let r): notice = UpdateNotice(kind: .ready, version: r.version.description)
            }
        }
        return notice.flatMap { dismissed.contains($0.key) ? nil : $0 }
    }

    /// The notice to toast in the front window, or nil: only while that window's sidebar is hidden (shown, the banner
    /// says it), once a launch for each step (`told`: the last one toasted), and never for a download's progress or behind the update's
    /// own dialog.
    public static func toast(_ notice: UpdateNotice?, told: UpdateNotice?, sidebarVisible: Bool, asking: Bool = false) -> UpdateNotice? {
        guard let notice, notice != told, !sidebarVisible, !asking else { return nil }
        if case .downloading = notice.kind { return nil }
        return notice
    }
}
