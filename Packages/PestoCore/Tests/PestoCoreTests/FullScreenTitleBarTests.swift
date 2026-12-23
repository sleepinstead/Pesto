import PestoCore
import Testing

/// The title bar macOS slides down at the top of a full-screen window: see-through over Pesto's own top, solid over a
/// page in its own full screen.
struct FullScreenTitleBarTests {
    @Test(.bug(id: "bug-1651"))
    func aPageInItsOwnFullScreenGetsASolidBar() {
        #expect(!FullScreenTitleBar.transparent(windowFullScreen: true, pageFullscreen: true),
                "a video full screen: the bar that slides down has a fill, not the video behind the lights")
    }

    /// macOS 27's bar is see-through even with its fill asked for (Pesto 1.0, macOS 27.3): Pesto's own opaque backing goes
    /// on that fill, behind the lights, whenever the bar has a fill, and never where it stays clear.
    @Test(.bug(id: "bug-1651"))
    func aSolidBarHasPestosOwnOpaqueBacking() {
        #expect(FullScreenTitleBar.backed(windowFullScreen: true, pageFullscreen: true),
                "a video full screen: an opaque view of Pesto's own behind the lights, whatever macOS's fill is")
        for window in [false, true] {
            for page in [false, true] {
                #expect(FullScreenTitleBar.backed(windowFullScreen: window, pageFullscreen: page)
                        == !FullScreenTitleBar.transparent(windowFullScreen: window, pageFullscreen: page),
                        "the backing comes and goes with the fill: window \(window), page \(page)")
            }
        }
    }

    @Test func theWindowsOwnFullScreenKeepsTheSidebarUnderTheBar() {
        #expect(FullScreenTitleBar.transparent(windowFullScreen: true, pageFullscreen: false),
                "window full screen without a page's: the bar shows the sidebar's colour under the lights, as before")
    }

    @Test func outOfFullScreenOrOnTheWayTheBarStaysClear() {
        // A page taking a plain window full screen: the window is on its way in, and a fill now draws a grey strip
        // over the growing page. The same on the way out, and in a plain window, where the bar is over Pesto's top.
        #expect(FullScreenTitleBar.transparent(windowFullScreen: false, pageFullscreen: true))
        #expect(FullScreenTitleBar.transparent(windowFullScreen: false, pageFullscreen: false))
    }
}
