import AppKit
import SwiftUI

private var passed = 0

private func expect(_ condition: @autoclosure () -> Bool, _ message: String, line: Int = #line) {
    guard condition() else {
        fputs("FAIL line \(line): \(message)\n", stderr)
        exit(1)
    }
    passed += 1
}

// MARK: - Minimal stubs for compiling SidebarRowView and SidebarJumpPill in isolation

final class ArcTooltipAnchorView: NSView {
    var text = ""
    override init(frame: NSRect) { super.init(frame: frame) }
    required init?(coder: NSCoder) { fatalError() }
}

protocol ArcTooltipTarget: AnyObject {}

final class FieldEditorTint {
    func apply(to field: NSTextField, selection: [NSAttributedString.Key: Any], caret: NSColor) {}
    func restore() {}
}

enum PestoLog {
    static func note(_ message: String) {}
}

struct SpacePalette {
    var isDark: Bool
    var textPrimary = Color.primary
    var textSecondary = Color.secondary
    var textTertiary = Color.secondary
    var hoverFill = Color.clear
    var selectedFill = Color.white.opacity(0.74)
    var separator = Color.gray
    var pillFill = Color.clear
    var pillHoverFill = Color.clear
    var countBadgeFill = Color.clear
}

enum PestoMetrics {
    static let rowCorner: CGFloat = 10
    static let roundness: CornerRoundness = .arc
}

enum SidebarListMetrics {
    static let gapTiming = CAMediaTimingFunction(name: .easeOut)
}

enum PageFirstClickPatch {
    static func bringsPestoForward(_ event: NSEvent?) -> Bool { false }
    static func broughtPestoForward(_ event: NSEvent?) -> Bool { false }
}

enum TestGesture {
    static func posted(_ event: NSEvent) -> Bool { false }
}

final class FocusRingLayer: CALayer {
    init(ink: NSColor, radius: CGFloat) { super.init() }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }
    func setInk(_ ink: NSColor) {}
}

@MainActor
final class DropBadgeView: NSView {
    func show(_ badge: DropDecor.Badge, colors: SidebarColors) {}
}

@MainActor
final class CombineDropPreview: NSView {
    enum Kind: Equatable { case folder, split }
    init(kind: Kind, target: Any, dragged: Any, depth: Int, palette: SpacePalette, favicons: Any) {
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }
}

@MainActor
final class FavoritePreviewCard {
    static let shared = FavoritePreviewCard()
    func cancel(_ view: NSView) {}
}

@MainActor
final class TabHoverCardController {
    static let shared = TabHoverCardController()
    func cancel(_ view: NSView) {}
}

final class FloatingSidebarPanel: NSPanel {
    var pestoWasActiveAtPress = false
}

extension NSView {
    var floatingSidebarPanel: FloatingSidebarPanel? { window as? FloatingSidebarPanel }
}

@MainActor
final class SpaceListView {
    enum RowKey: Hashable { case item(UUID) }
    struct Settings { var switchTabsFromBehind = false }
    struct Store {
        var settings = Settings()
        func item(_ id: UUID) -> Any? { nil }
    }
    var store = Store()
    var palette = SpacePalette(isDark: false)
    var favicons: Any = ()
    func depth(of key: RowKey) -> Int { 0 }
    func beginDrag(_ id: UUID, from row: SidebarRowView, event: NSEvent) {}
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

// MARK: - Helpers

private func lightPalette() -> SpacePalette { SpacePalette(isDark: false) }

private func darkPalette() -> SpacePalette { SpacePalette(isDark: true) }

private func fillLayer(of row: SidebarRowView) -> CALayer {
    guard let fill = row.layer?.sublayers?.first else {
        fputs("FAIL: missing fillLayer\n", stderr)
        exit(1)
    }
    return fill
}

private func pathPointer(_ path: CGPath?) -> UnsafeMutableRawPointer? {
    path.map { Unmanaged.passUnretained($0).toOpaque() }
}

private func shadowLayer(in fill: CALayer) -> CALayer? {
    fill.sublayers?.first
}

@MainActor
private func makeRowHost(colors: SidebarColors, rowY: CGFloat, rowWidth: CGFloat = 220, rowHeight: CGFloat = 41)
    -> (window: NSWindow, scroll: NSScrollView, document: FlippedView, row: SidebarRowView, list: SpaceListView) {
    let window = NSWindow(contentRect: NSRect(x: -2000, y: -2000, width: 300, height: 400),
                          styleMask: [.titled], backing: .buffered, defer: false)
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 240, height: 400))
    let document = FlippedView(frame: NSRect(x: 0, y: 0, width: 240, height: 800))
    scroll.documentView = document
    window.contentView?.addSubview(scroll)

    let list = SpaceListView()
    let row = SidebarRowView(key: .item(UUID()), list: list, colors: colors)
    row.frame = NSRect(x: 10, y: rowY, width: rowWidth, height: rowHeight)
    document.addSubview(row)
    window.contentView?.layoutSubtreeIfNeeded()
    return (window, scroll, document, row, list)
}

// MARK: - Tests

@MainActor
private func testUnselectedRowAttachesNoShadowLayer() {
    let colors = SidebarColors(lightPalette())
    let host = makeRowHost(colors: colors, rowY: 200)
    let fill = fillLayer(of: host.row)

    expect((fill.sublayers ?? []).isEmpty, "unselected row should not attach a shadow sublayer")
    expect(host.row.debugShadow == "none", "unselected debugShadow should be none")
    expect(host.row.debugShadowFalls == "none", "unselected debugShadowFalls should be none")
    expect(host.row.debugDrawnLook.contains("lifted=0"), "unselected debugDrawnLook should report lifted=0")

    host.row.setLifted(false)
    host.row.needsLayout = true
    host.row.layoutSubtreeIfNeeded()
    expect((fill.sublayers ?? []).isEmpty, "setLifted(false) and layout must not create sublayers")
}

@MainActor
private func testLiftCreatesTheShadowInALightTheme() {
    let darkColors = SidebarColors(darkPalette())
    let darkHost = makeRowHost(colors: darkColors, rowY: 200)
    darkHost.row.setLifted(true)
    expect((fillLayer(of: darkHost.row).sublayers ?? []).isEmpty, "Arc dark theme row should not create shadow layers")

    let lightColors = SidebarColors(lightPalette())
    let host = makeRowHost(colors: lightColors, rowY: 200)
    let fill = fillLayer(of: host.row)
    host.row.setLifted(true)

    expect(fill.sublayers?.count == 1, "Arc light lift should attach only shadowLayer, got \(fill.sublayers?.count ?? 0)")
    let shadow = shadowLayer(in: fill)
    let mask = shadow?.mask as? CAShapeLayer
    expect(shadow != nil && mask != nil, "Arc lift should create shadowLayer and CAShapeLayer shadowMask")
    expect(host.row.debugShadow == "opacity=0.20 radius=0.8 drop=1.0", "unexpected Arc shadow: \(host.row.debugShadow)")
    expect(host.row.debugShadowFalls == "inside=no below=yes", "unexpected Arc shadowFalls: \(host.row.debugShadowFalls)")
    expect(host.row.debugDrawnLook.contains("lifted=1"), "Arc lifted row should report lifted=1")

    host.row.setLifted(false)
    expect(shadow?.isHidden == true && shadow?.shadowOpacity == 0, "unselecting should hide shadowLayer and zero opacity")
    expect(host.row.debugShadow == "none", "unselected Arc debugShadow should be none")
    expect(host.row.debugShadowFalls == "none", "unselected Arc debugShadowFalls should be none")
}

@MainActor
private func testPathCachingReusesPathsUntilGeometryChanges() {
    let colors = SidebarColors(lightPalette())
    let host = makeRowHost(colors: colors, rowY: 200, rowWidth: 220)
    let fill = fillLayer(of: host.row)
    host.row.setLifted(true)

    let shadow = shadowLayer(in: fill)
    let mask = shadow?.mask as? CAShapeLayer

    let pShadow = pathPointer(shadow?.shadowPath)
    let pMask = pathPointer(mask?.path)

    // Repeat layout and setLifted(true) at the same size: CGPaths must be reused.
    host.row.needsLayout = true
    host.row.layoutSubtreeIfNeeded()
    host.row.setLifted(true)
    expect(pathPointer(shadow?.shadowPath) == pShadow, "unchanged layout must reuse shadowPath")
    expect(pathPointer(mask?.path) == pMask, "unchanged layout must reuse shadowMask.path")

    // Resize width: CGPaths must rebuild to match the new bounds.
    host.row.frame = NSRect(x: 10, y: 200, width: 260, height: 41)
    host.row.needsLayout = true
    host.row.layoutSubtreeIfNeeded()
    expect(pathPointer(shadow?.shadowPath) != pShadow, "resized row must rebuild shadowPath")
    expect(pathPointer(mask?.path) != pMask, "resized row must rebuild shadowMask.path")
    expect(abs((shadow?.shadowPath?.boundingBox.width ?? 0) - 260) < 0.01, "rebuilt shadowPath should match new width")
}

@MainActor
private func testJumpPillSkipsArrowRebuildWhenEdgeUnchanged() {
    let window = NSWindow(contentRect: NSRect(x: -2000, y: -2000, width: 300, height: 400),
                          styleMask: [.titled], backing: .buffered, defer: false)
    let pill = SidebarJumpPill(frame: NSRect(origin: .zero, size: SidebarJumpPill.size))
    window.contentView?.addSubview(pill)

    guard let disc = pill.layer?.sublayers?.first, let arrow = disc.sublayers?.first else {
        fputs("FAIL: missing disc/arrow sublayers on SidebarJumpPill\n", stderr)
        exit(1)
    }

    pill.show(edge: .top, title: "First Tab", animated: false)
    expect(pill.edge == .top && !pill.isHidden, "pill should show at top edge")
    expect(pill.tip == "First Tab", "pill tip should match title")
    expect(arrow.contents != nil, "first show must render arrow contents")

    // Put a sentinel object on arrow.contents: scrolling while edge stays .top must not call setArrow.
    let sentinel = NSObject()
    arrow.contents = sentinel
    pill.show(edge: .top, title: "Renamed Tab", animated: true)
    expect(pill.tip == "Renamed Tab", "tip should still update when edge is unchanged")
    expect((arrow.contents as AnyObject?) === sentinel, "show with unchanged edge must skip setArrow")

    // Changing edge from .top to .bottom must rebuild the arrow.
    pill.show(edge: .bottom, title: "Renamed Tab", animated: false)
    expect(pill.edge == .bottom, "pill edge should switch to bottom")
    expect((arrow.contents as AnyObject?) !== sentinel && arrow.contents != nil, "changing edge must update arrow contents")

    // Clicking hides the pill and clears edge; showing again must rebuild the arrow.
    pill.click()
    expect(pill.edge == nil && pill.isHidden, "click must hide pill and clear edge")
    arrow.contents = sentinel
    pill.show(edge: .bottom, title: "Back Again", animated: false)
    expect(pill.edge == .bottom && !pill.isHidden, "showing after click must display pill")
    expect((arrow.contents as AnyObject?) !== sentinel && arrow.contents != nil, "showing after hide must rebuild arrow")
}

@MainActor
private func testAThemeChangeTakesTheShadowAwayAndBringsItBack() {
    let host = makeRowHost(colors: SidebarColors(lightPalette()), rowY: 200)
    host.row.setLifted(true)
    expect(host.row.debugShadow == "opacity=0.20 radius=0.8 drop=1.0", "a light theme's lift")
    host.row.setColors(SidebarColors(darkPalette()))
    host.row.setLifted(true)
    expect(host.row.debugShadow == "none", "a dark theme's row has no shadow")
    host.row.setColors(SidebarColors(lightPalette()))
    host.row.setLifted(true)
    expect(host.row.debugShadow == "opacity=0.20 radius=0.8 drop=1.0", "back on a light theme: \(host.row.debugShadow)")
}

@main
struct SidebarRowLayersTests {
    @MainActor
    static func main() {
        _ = NSApplication.shared
        testUnselectedRowAttachesNoShadowLayer()
        testLiftCreatesTheShadowInALightTheme()
        testPathCachingReusesPathsUntilGeometryChanges()
        testAThemeChangeTakesTheShadowAwayAndBringsItBack()
        testJumpPillSkipsArrowRebuildWhenEdgeUnchanged()
        print("SidebarRowLayersTests: \(passed) checks passed")
    }
}
