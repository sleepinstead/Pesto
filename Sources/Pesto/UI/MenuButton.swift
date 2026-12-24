import AppKit
import SwiftUI

/// A SwiftUI button that opens an `NSMenu` under itself: SwiftUI's own `Menu` can't have Pesto's look (PestoMenu).
struct MenuButton<Label: View>: View {
    let menu: () -> NSMenu
    @ViewBuilder let label: Label
    @State private var anchor = Anchor()

    var body: some View {
        Button {
            menu().toggle(from: anchor.view, at: NSPoint(x: 0, y: -4))
        } label: { label }
            .background(AnchorView(view: anchor.view))
    }

    @MainActor private final class Anchor { let view = NSView() }
    private struct AnchorView: NSViewRepresentable {
        let view: NSView
        func makeNSView(context: Context) -> NSView { view }
        func updateNSView(_ view: NSView, context: Context) {}
    }
}
