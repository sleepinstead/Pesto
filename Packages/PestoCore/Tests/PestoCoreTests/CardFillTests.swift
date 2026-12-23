import PestoCore
import Foundation
import Testing

/// Pesto keeps the card's inset in full screen, sidebar shown or not; Edge to edge fills a window.
struct CardFillTests {
    @Test func theInsetStaysWithoutEdgeToEdge() {
        for fullScreen in [false, true] {
            for sidebarShown in [false, true] {
                #expect(!CardFill.fillsWindow(edgeToEdge: false, fullScreen: fullScreen, sidebarShown: sidebarShown))
                for rounded in [false, true] {
                    #expect(CardFill.cornerRadius(edgeToEdge: false, roundedCorners: rounded, fullScreen: fullScreen,
                                                  sidebarShown: sidebarShown, radius: 6) == 6)
                }
            }
        }
    }

    /// The edge-to-edge setting (bug-24) fills a window, square unless Rounded corners is on (Ideas bug-582).
    @Test func edgeToEdgeFillsAWindow() {
        for sidebarShown in [false, true] {
            #expect(CardFill.fillsWindow(edgeToEdge: true, fullScreen: false, sidebarShown: sidebarShown))
            #expect(!CardFill.fillsWindow(edgeToEdge: true, fullScreen: true, sidebarShown: sidebarShown))
            #expect(CardFill.cornerRadius(edgeToEdge: true, roundedCorners: false, fullScreen: false, sidebarShown: sidebarShown, radius: 6) == 0)
            #expect(CardFill.cornerRadius(edgeToEdge: true, roundedCorners: true, fullScreen: false, sidebarShown: sidebarShown, radius: 6) == 6)
            #expect(CardFill.cornerRadius(edgeToEdge: true, roundedCorners: false, fullScreen: true, sidebarShown: sidebarShown, radius: 6) == 6)
        }
    }

    @Test func roundedCornersIsOffByDefault() throws {
        #expect(!AppSettings().edgeToEdgeRoundedCorners)
        #expect(!(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))).edgeToEdgeRoundedCorners)
    }
}
