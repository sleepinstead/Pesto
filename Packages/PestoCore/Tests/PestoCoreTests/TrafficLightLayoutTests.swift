import PestoCore
import Testing

/// The browser window's traffic lights keep the system's spacing (bug-445).
struct TrafficLightLayoutTests {
    /// macOS 15 lays the buttons out 20 pt apart (14 pt wide, 6 pt gaps); they move to x 19 and
    /// stay 20 pt apart, not Pesto's old 24.
    @Test(.bug(id: "bug-445"))
    func sequoiaKeepsItsSpacing() {
        #expect(TrafficLightLayout.originsX(system: [7, 27, 47]) == [18, 38, 58])
    }

    /// macOS 26 lays them out 23 pt apart (AppKit at 9/32/55 in this window style); Pesto's
    /// sit at 19/42/65.
    @Test(.bug(id: "bug-445"))
    func tahoeKeepsItsSpacing() {
        #expect(TrafficLightLayout.originsX(system: [9, 32, 55]) == [18, 41, 64])
    }

    /// On macOS 26 a Pesto linked on its SDK gets the glass buttons, 23 pt apart; 0.1.59, which recorded SDK 14.0, got
    /// macOS 14's flat ones 20 pt apart (measured on macOS 26.7 with the same window linked on SDK 27.2 and marked 14.0
    /// by vtool: close/minimize at 9/32 against 7/27). On macOS 15 20 pt is its own look.
    @Test(.bug(id: "bug-876"))
    func onlyTheSystemsOwnButtonsAreItsLook() {
        #expect(TrafficLightLayout.isCurrentLook(pitch: 23, macOSMajor: 26))
        #expect(TrafficLightLayout.isCurrentLook(pitch: 23, macOSMajor: 27))
        #expect(!TrafficLightLayout.isCurrentLook(pitch: 20, macOSMajor: 26))
        #expect(TrafficLightLayout.isCurrentLook(pitch: 20, macOSMajor: 15))
        #expect(!TrafficLightLayout.isCurrentLook(pitch: 23, macOSMajor: 15))
    }

    /// Already in place (each layout pass runs this again): nothing moves.
    @Test func alreadyPlacedStaysPut() {
        #expect(TrafficLightLayout.originsX(system: [19, 39, 59]) == [18, 38, 58])
        #expect(TrafficLightLayout.originsX(system: []) == [])
    }
}

/// The window's own traffic lights around full screen with the sidebar hidden (bug-1175).
struct WindowButtonsHiddenTests {
    /// The report: leaving full screen with the sidebar hidden, the lights showed at the window's corner over the page
    /// through the whole exit and went late. They go as the exit starts now.
    @Test(.bug(id: "bug-1175"))
    func theyGoAsFullScreenStartsToEnd() {
        #expect(TrafficLightLayout.windowButtonsHidden(sidebarHidden: true, fullScreen: true, leavingFullScreen: true))
    }

    /// Full screen with the sidebar hidden keeps them for the title bar at the top (bug-308); a window hides them (Arc).
    @Test func fullScreenKeepsThemAndAWindowHidesThem() {
        #expect(!TrafficLightLayout.windowButtonsHidden(sidebarHidden: true, fullScreen: true, leavingFullScreen: false))
        #expect(TrafficLightLayout.windowButtonsHidden(sidebarHidden: true, fullScreen: false, leavingFullScreen: false))
    }

    /// A docked sidebar always shows them, in full screen, out of it and on the way.
    @Test func aShownSidebarAlwaysHasThem() {
        for fullScreen in [false, true] {
            for leaving in [false, true] {
                #expect(!TrafficLightLayout.windowButtonsHidden(sidebarHidden: false, fullScreen: fullScreen, leavingFullScreen: leaving))
            }
        }
    }
}

/// The floating sidebar's panel never keeps a full-screen window from leaving full screen (bug-1175).
struct FloatingPanelFullScreenRoleTests {
    /// The report: after the sidebar slid out in full screen, the window couldn't leave it properly. Over a full-screen
    /// window the panel only rides along.
    @Test(.bug(id: "bug-1175"))
    func overAFullScreenWindowThePanelRidesAlong() {
        #expect(TrafficLightLayout.floatingPanelRole(windowFullScreen: true) == .auxiliary)
    }

    /// The report (0.1.63, macOS 27): Pesto reopened in full screen, the pointer touched the left edge and the hidden
    /// sidebar came out, and the screen slid to the desktop: an empty desktop with Pesto still in the menu bar, and the
    /// sidebar blurring the desktop instead of the page. A full-screen-capable panel can't share a full-screen window's
    /// Space, so macOS took the screen to the panel. Over a full-screen window it rides along, on that window's Space.
    @Test(.bug(id: "bug-1177"))
    func theSidebarOutOverAFullScreenWindowStaysOnItsSpace() {
        let role = TrafficLightLayout.floatingPanelRole(windowFullScreen: true)
        #expect(role == .auxiliary)
        #expect(role != .primary)
    }

    /// In a window it stays full-screen capable, which gives its green button the arrows (bug-1107).
    @Test func inAWindowItKeepsTheFullScreenArrows() {
        #expect(TrafficLightLayout.floatingPanelRole(windowFullScreen: false) == .primary)
    }
}

/// The window's own traffic lights once full screen has ended with the sidebar hidden (bug-1177).
struct WindowButtonsAfterFullScreenTests {
    /// The report, on 0.1.64: out of full screen with the sidebar hidden, the lights stayed in the window over the
    /// toolbar's buttons. They were hidden as the exit started (bug-1175) and AppKit, putting the title bar back into the
    /// window, showed them again; nothing changed for Pesto then, so it never hid them again. The end of a way into or
    /// out of full screen sets them again.
    @Test(.bug(id: "bug-1177"))
    func theEndOfFullScreenSetsThemAgain() {
        #expect(TrafficLightLayout.setsWindowButtons(hidden: true, applied: true, fullScreenChanged: true))
    }

    /// Otherwise only a change sets them, so the sidebar's slide animates them once.
    @Test func otherwiseOnlyAChangeSetsThem() {
        #expect(!TrafficLightLayout.setsWindowButtons(hidden: true, applied: true, fullScreenChanged: false))
        #expect(!TrafficLightLayout.setsWindowButtons(hidden: false, applied: false, fullScreenChanged: false))
        #expect(TrafficLightLayout.setsWindowButtons(hidden: true, applied: false, fullScreenChanged: false))
        #expect(TrafficLightLayout.setsWindowButtons(hidden: false, applied: true, fullScreenChanged: false))
    }

    /// The red close button looked smaller than the other two on macOS 27 (beOne61, bug-1548): Pesto draws none of them,
    /// AppKit does, and they stay three equal discs, the same size on one row, evenly spaced and equally opaque. What
    /// made the red one look smaller is macOS 27's light rim, which on a mid-light sidebar is the background's own
    /// lightness on red only.
    @Test(.bug(id: "bug-1548"))
    func theThreeLightsAreEqualDiscs() {
        let tahoe = [TrafficLightLayout.Light(x: 13, y: 9, width: 14, height: 14, alpha: 1),
                     .init(x: 36, y: 9, width: 14, height: 14, alpha: 1), .init(x: 59, y: 9, width: 14, height: 14, alpha: 1)]
        #expect(TrafficLightLayout.equalDiscs(tahoe))
        var smaller = tahoe; smaller[0] = .init(x: 14, y: 10, width: 12, height: 12, alpha: 1)
        #expect(!TrafficLightLayout.equalDiscs(smaller))
        var faded = tahoe; faded[0].alpha = 0.8
        #expect(!TrafficLightLayout.equalDiscs(faded))
        var off = tahoe; off[0].x = 11
        #expect(!TrafficLightLayout.equalDiscs(off))
        #expect(!TrafficLightLayout.equalDiscs(Array(tahoe.prefix(2))))
    }
}

/// ⌘S slides the docked sidebar. The window's traffic lights stand still on a bar, and without one they go with the sidebar.
struct SidebarSlideLightsTests {
    @Test(.bug(id: "bug-2022"), .bug(id: "bug-2283"))
    func theyRideOnlyWithoutABar() {
        #expect(TrafficLightLayout.windowButtonsRideSlide(sidebarFloats: false, pageFullScreen: false, barShown: false))
        #expect(!TrafficLightLayout.windowButtonsRideSlide(sidebarFloats: false, pageFullScreen: false, barShown: true))
        #expect(!TrafficLightLayout.windowButtonsRideSlide(sidebarFloats: true, pageFullScreen: false, barShown: false))
        #expect(!TrafficLightLayout.windowButtonsRideSlide(sidebarFloats: false, pageFullScreen: true, barShown: false))
    }
}

/// The lights Pesto draws in full screen.
struct FullScreenLightsTests {
    /// One set stays for a docked sidebar and for the bar that is there without it, so ⌘S never swaps one for another. A
    /// page in full screen has none, and in a window they are the system's.
    @Test(.bug(id: "bug-2281")) func oneSetStaysThroughTheSlide() {
        for sidebar in [true, false] {
            #expect(TrafficLightLayout.shellDrawsLights(fullScreen: true, pageFullScreen: false, sidebarDocked: sidebar, barShown: true))
            #expect(!TrafficLightLayout.shellDrawsLights(fullScreen: true, pageFullScreen: true, sidebarDocked: sidebar, barShown: true))
            #expect(!TrafficLightLayout.shellDrawsLights(fullScreen: false, pageFullScreen: false, sidebarDocked: sidebar, barShown: true))
        }
        #expect(TrafficLightLayout.shellDrawsLights(fullScreen: true, pageFullScreen: false, sidebarDocked: true, barShown: false))
        #expect(!TrafficLightLayout.shellDrawsLights(fullScreen: true, pageFullScreen: false, sidebarDocked: false, barShown: false))
    }
}

/// The floating sidebar drawn in the window takes the window's own lights into its top row, on either side.
struct FloatingSidebarLightsTests {
    /// A 328 pt sidebar resting 5 pt in: from the docked spot, the lights go 5 pt right on the left, 5 pt left on the right.
    @Test func theyGoFromTheDockedSpotToTheFloatingOne() {
        #expect(TrafficLightLayout.floatingShift(sidebarX: 5, dockedX: 0, retreat: 0, side: .left) == 5)
        #expect(TrafficLightLayout.floatingShift(sidebarX: 947, dockedX: 952, retreat: 0, side: .right) == -5)
    }

    /// As the Library comes in the sidebar backs out by its own edge, and the lights with it.
    @Test func theyBackOutWithTheSidebar() {
        #expect(TrafficLightLayout.floatingShift(sidebarX: 5, dockedX: 0, retreat: 100, side: .left) == -95)
        #expect(TrafficLightLayout.floatingShift(sidebarX: 947, dockedX: 952, retreat: 100, side: .right) == 95)
    }
}
