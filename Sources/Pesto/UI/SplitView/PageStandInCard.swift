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
        VStack(spacing: DialogMetrics.gap) {
            VStack(spacing: 14) {
                DialogTile(symbol: symbol)
                VStack(spacing: 5) {
                    Text(title).textLine(16, 21, weight: .title).foregroundStyle(Color(palette.title))
                    Text(message).textLine(13, 19).foregroundStyle(Color(palette.body))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) { buttons }
        }
        .padding(DialogMetrics.inset)
        .frame(width: 360)
        .modifier(DialogSurface())
        .environment(\.dialogPalette, palette)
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
                        message: "A page shows in one window at a time. Click here to see it in this window.") {
            DialogButton(title: "Show Here", kind: .hue(.blue), fills: true, action: showHere)
        }
    }
}
