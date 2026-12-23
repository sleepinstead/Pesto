import AppKit
import SwiftUI

/// Help ▸ Essential Keyboard Shortcuts: a 475 × 462 pt floating window at the top right of the screen, with five shortcuts
/// as the user has them bound and View All, which opens the whole list in Settings.
@MainActor
final class EssentialShortcutsWindow {
    static let shared = EssentialShortcutsWindow()
    private var panel: NSPanel?

    /// The rows: Arc's five, with Pesto's action for each.
    static let rows: [(action: String, title: String, detail: String)] = [
        ("newTab", "Open a New Tab", "Open the Command Bar to create a new tab"),
        ("recentTab", "Switch to a Recent Tab", "Hold this to quickly switch between recent tabs"),
        ("copyURL", "Copy Page URL", "Copy the current tab's URL without trackers"),
        ("addSplitView", "Add Split View", "View multiple websites side-by-side"),
        ("newLittleWindow", "Open Little Window", "Use a smaller browser window for quick searches"),
    ]

    func show(bindings: KeyBindingRegistry, viewAll: @escaping () -> Void) {
        if let panel {
            panel.makeKeyAndOrderFront(nil)
            return
        }
        let size = NSSize(width: 475, height: 462)
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
        p.titlebarAppearsTransparent = true
        p.titleVisibility = .hidden
        p.title = "Essential Keyboard Shortcuts"
        p.isMovableByWindowBackground = true
        p.level = .floating
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.isOpaque = false
        p.backgroundColor = .clear
        p.standardWindowButton(.zoomButton)?.isEnabled = false
        let host = NSHostingView(rootView: EssentialShortcutsView(bindings: bindings, viewAll: { [weak p] in
            p?.close()
            viewAll()
        }))
        host.sizingOptions = []  // the title bar sits inside Arc's 462 pt, so the view doesn't size the window
        p.contentView = host
        p.setFrame(NSRect(origin: .zero, size: size), display: false)
        if let screen = TestScreen.screen ?? NSScreen.main {
            let v = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: v.maxX - size.width - 10, y: v.maxY - size.height - 10))
        }
        panel = p
        p.makeKeyAndOrderFront(nil)
    }
}

private struct EssentialShortcutsView: View {
    let bindings: KeyBindingRegistry
    let viewAll: () -> Void
    @Environment(\.colorScheme) private var scheme
    /// Read as it draws: the panel stays from one opening to the next, and kept the colours of its first (bug-2263).
    private var palette: DialogPalette { scheme == .light ? .light : .dark }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Text("Essential Keyboard Shortcuts").textLine(20, 26, weight: .title).foregroundStyle(Color(palette.title))
                Spacer(minLength: 8)
                DialogButton(title: "View All", size: .medium, action: viewAll)
            }
            .frame(height: 28)
            .padding(.top, 37.5)
            .padding(.bottom, 3)
            ForEach(Array(EssentialShortcutsWindow.rows.enumerated()), id: \.offset) { i, row in
                if i > 0 { Rectangle().fill(palette.line).frame(height: 1) }
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.title).textLine(14, 19, weight: .medium).foregroundStyle(Color(palette.title))
                        Text(row.detail).textLine(12, 16).foregroundStyle(Color(palette.body)).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 4) {
                        ForEach(Array((bindings.action(row.action)?.primary?.caps ?? []).enumerated()), id: \.offset) { _, cap in
                            Text(cap == "⇥" ? "tab" : cap).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(palette.keyLabel))
                                .padding(.horizontal, 6).frame(minWidth: 26, minHeight: 26)
                                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(palette.pressed))
                        }
                    }
                }
                .frame(height: 72)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 30)
        .frame(width: 475, height: 462, alignment: .topLeading)
        .background(GlassSurface(corner: 0, dark: palette.isDark).ignoresSafeArea())
        .environment(\.dialogPalette, palette)
    }
}
