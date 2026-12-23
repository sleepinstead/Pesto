import AppKit
import Observation
import SwiftUI

// The first launch's intro before the onboarding cover (bug-1877): Pesto's four colours come in one at a time,
// circle the middle and curl into Pesto's mark, which lands on the cover. FirstLaunchIntro (PestoCore) holds every position
// and fade; this draws them.

/// One run of the intro: its clock and Escape.
@MainActor
@Observable
final class FirstLaunchIntroPlayer {
    /// When the show started: once its window is on screen (`begin()`), not when onboarding was made.
    @ObservationIgnored private var started: Date?
    private(set) var skippedAt: Double?
    @ObservationIgnored private var ended = false
    @ObservationIgnored private let onEnd: (_ skipped: Bool) -> Void

    /// The window is shown at once on a first launch; if it somehow isn't, the show starts anyway after this long,
    /// so onboarding never waits on it.
    static let beginAnyway: Duration = .seconds(2)

    init(onEnd: @escaping (_ skipped: Bool) -> Void) {
        self.onEnd = onEnd
        // The frames come from TimelineView; the end is watched here so it comes even while the window is hidden.
        Task { @MainActor [weak self] in
            let made = ContinuousClock.now
            while let self, !self.ended {
                if self.started == nil, ContinuousClock.now - made > Self.beginAnyway { self.begin() }
                if self.started != nil, self.frame(at: Date()).ended { self.end(); return }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// The window is on screen: the show's clock starts.
    func begin() {
        guard started == nil else { return }
        started = Date()
        PestoLog.note("first launch intro: on screen")
    }

    /// Seconds into the show; it holds at its first frame until `begin()`.
    func elapsed(at date: Date) -> Double { started.map { max(0, date.timeIntervalSince($0)) } ?? 0 }

    func frame(at date: Date) -> FirstLaunchIntro.Frame {
        FirstLaunchIntro.frame(at: elapsed(at: date), skippedAt: skippedAt)
    }

    /// Escape: the show fades and the cover comes in whole.
    func skip() {
        let t = elapsed(at: Date())
        // Once the show is over there is nothing to skip.
        guard skippedAt == nil, t < FirstLaunchIntro.length else { return }
        skippedAt = t
        PestoLog.note("first launch intro: skipped at \(String(format: "%.1f", t)) s")
    }

    private func end() {
        guard !ended else { return }
        ended = true
        PestoLog.note("first launch intro: ended\(skippedAt == nil ? "" : " (skipped)")")
        onEnd(skippedAt != nil)
    }
}

/// What the intro draws: the four colours and the mark over a backdrop that hides the cover's art. It has no buttons;
/// Escape skips it. The cover's own words wait under it and come in as `frame.cover` says.
struct FirstLaunchIntroView: View {
    let player: FirstLaunchIntroPlayer
    let frame: FirstLaunchIntro.Frame
    let c: ImportColors

    private static let size = ImportWindowController.size

    static let colours: [Color] = ["#ffba79", "#e79398", "#9887bb", "#626994"].map { Color(hex: $0) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Only the art needs hiding: the column's background is the same colour, and its words wait for their turn.
            c.background
                .frame(width: Self.size.width - ImportMetrics.artX, height: Self.size.height)
                .offset(x: ImportMetrics.artX)
                .opacity(frame.stage)
            Canvas { ctx, _ in
                for dot in frame.dots { draw(dot, in: &ctx) }
                if let mark = frame.mark { draw(mark, in: &ctx) }
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .opacity(frame.show)
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel("Welcome to Pesto")
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background {
            // No Skip button: Escape alone ends it early.
            Button("") { player.skip() }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
    }

    private func draw(_ dot: FirstLaunchIntro.Dot, in ctx: inout GraphicsContext) {
        let c = Self.colours[dot.colour]
        if dot.rippleOpacity > 0 {
            let r = dot.ripple
            ctx.stroke(Path(ellipseIn: CGRect(x: dot.center.x - r, y: dot.center.y - r, width: 2 * r, height: 2 * r)),
                       with: .color(c.opacity(dot.rippleOpacity)), lineWidth: 1.5)
        }
        guard dot.opacity > 0, dot.size > 0 else { return }
        let d = dot.size
        ctx.fill(Path(ellipseIn: CGRect(x: dot.center.x - d / 2, y: dot.center.y - d / 2, width: d, height: d)),
                 with: .color(c.opacity(dot.opacity)))
    }

    private func draw(_ mark: FirstLaunchIntro.Mark, in ctx: inout GraphicsContext) {
        guard let image = BrandMark.image else { return }
        ctx.opacity = mark.opacity
        ctx.draw(Image(nsImage: image), in: mark.rect)
    }
}

/// How far the cover's mark, title, words and button have come in while the intro hands over to it; all there
/// otherwise.
private struct CoverRevealKey: EnvironmentKey {
    static let defaultValue = FirstLaunchIntro.Cover.shown
}

extension EnvironmentValues {
    var coverReveal: FirstLaunchIntro.Cover {
        get { self[CoverRevealKey.self] }
        set { self[CoverRevealKey.self] = newValue }
    }
}

extension View {
    /// One of the cover's parts coming in: up from 8 pt below as it fades in.
    func coverReveal(_ v: Double) -> some View {
        opacity(v).offset(y: 8 * (1 - v))
    }
}
