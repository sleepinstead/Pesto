import SwiftUI

/// What a pane card shows over the blurred snapshot of a page that is somewhere else: a full-screen video in its own
/// Space (VideoSpaceStandIn) or a tab open in another window (ElsewhereStandIn). The dialogs' card and buttons
/// (DialogSurface, DialogButton), on a dimmed page, so a missing snapshot is never a
/// bare black page area.
struct PageStandInCard<Buttons: View>: View {
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder let buttons: Buttons
    private let palette = DialogPalette.app

    var body: some View {
        DialogCard(palette: palette) {
            DialogHeading(title: title, message: message, picture: .symbol(symbol))
            HStack(spacing: DialogMetrics.rowGap) { buttons }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.35))
    }
}

/// Over the blurred snapshot of a tab whose page another window has (PageElsewhere): where the page is, and the way to
/// bring it here. A click anywhere in this window does that too, as in Arc; the card says so, where Arc showed only
/// the blur and people took the window for blank (Discord, Abid, 13 Dec 2026).
struct ElsewhereStandIn: View {
    let showHere: () -> Void

    var body: some View {
        PageStandInCard(symbol: "macwindow.on.rectangle", title: "Open in another window",
                        message: "A page shows in one window at a time.") {
            DialogButton(title: "Show Here", kind: .main, size: .dialog, fills: true, leads: true, action: showHere)
        }
    }
}
