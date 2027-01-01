import CoreGraphics
import Foundation

/// The panel the address's sliders open: four buttons for the page, its extensions, the site's switches and the connection.
/// It is one of Hash's pop-up lists (ListPanelLayout); this is what it holds and where its tiles go.
public enum SitePanel {
    /// As wide as the page's four buttons.
    public static let width: CGFloat = 260

    public enum Switch: String, Equatable, Sendable, CaseIterable {
        case adBlocking, developerMode, pictureInPicture, darkWebsite

        public var title: String {
            switch self {
            case .adBlocking: return "Ad Blocking"
            case .developerMode: return "Developer Mode"
            case .pictureInPicture: return "Auto Picture in Picture"
            case .darkWebsite: return "Dark Website"
            }
        }
        public var symbol: String {
            switch self {
            case .adBlocking: return "shield"
            case .developerMode: return "hammer"
            case .pictureInPicture: return "pip"
            case .darkWebsite: return "moon"
            }
        }
        /// Said after the title: the blocker works on a page as it loads.
        public func note(on: Bool) -> String { self == .adBlocking && !on ? "Reload to apply" : "" }
    }

    /// The switches a page gets. One without a site has nothing to switch, and only web pages are blocked or darkened.
    /// `developerMode`: Settings ▸ Tabs has it on (bug-2326).
    public static func switches(hasSite: Bool, isWebPage: Bool, canDarken: Bool, developerMode: Bool = true) -> [Switch] {
        guard hasSite else { return [] }
        return Switch.allCases.filter {
            switch $0 {
            case .adBlocking: return isWebPage
            case .darkWebsite: return isWebPage && canDarken
            case .developerMode: return developerMode
            case .pictureInPicture: return true
            }
        }
    }

    /// The buttons and the extensions share one grid of squares, in line with the headings.
    public enum Grid {
        public static let across = 4
        public static let gap: CGFloat = 8, inset: CGFloat = 8, top: CGFloat = 4, bottom: CGFloat = 6
        public static var rowWidth: CGFloat { width - 2 * ListPanelLayout.inset }

        public static var side: CGFloat { ((rowWidth - 2 * inset - CGFloat(across - 1) * gap) / CGFloat(across)).rounded(.down) }

        public static func frame(_ i: Int) -> CGRect {
            return CGRect(x: inset + CGFloat(i % across) * (side + gap), y: top + CGFloat(i / across) * (side + gap), width: side, height: side)
        }

        public static func height(count: Int) -> CGFloat { count == 0 ? 0 : frame(count - 1).maxY + bottom }
    }

    /// Whether the panel is still about the page in front: its switches are the site's it was opened for. A page of the same
    /// site keeps it, as one that changes its own address does.
    public static func stays(openedOn: (tab: UUID?, url: String), now: (tab: UUID?, url: String)) -> Bool {
        openedOn.tab == now.tab && AppSettings.siteKey(for: openedOn.url) == AppSettings.siteKey(for: now.url)
    }

    /// Whether it ends at its button's right side, as from the end of the toolbar's address. Not where it would leave the
    /// window on the left: the sidebar's address ends nearer to that than the panel is wide.
    public static func alignsRight(buttonMaxX: CGFloat, windowMinX: CGFloat, margin: CGFloat = 8) -> Bool {
        buttonMaxX - width >= windowMinX + margin
    }
}
