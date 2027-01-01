import Foundation

/// The list under the toolbar's Developer button, as key-action identifiers, a separator between sections. It holds what
/// the developer bar once had a button each for, and the way out of Developer Mode for the page's site.
public enum DeveloperMenuRows {
    public static let sections: [[String]] = [
        ["jsConsole", "networkPanel", "inspectElement"],
        ["capturePage", "capturePortrait"],
        ["toggleDeveloperMode"],
    ]

    /// The button names the subject, so its rows are shorter than the menu bar's. nil: the row keeps its command's name.
    public static func title(_ id: String) -> String? {
        switch id {
        case "jsConsole": "Console"
        case "networkPanel": "Network"
        case "inspectElement": "Inspect Element"
        case "capturePage": "Capture…"
        case "capturePortrait": "Capture in Portrait Mode"
        case "toggleDeveloperMode": "Turn Off Developer Mode"
        default: nil
        }
    }
}

/// What marks a page in Developer Mode: a thin dashed line in the ink of what it is drawn on, under the toolbar and round
/// the open tab in the sidebar.
public enum DeveloperMark {
    public static let lineWidth: Double = 1
    /// Drawn, then left out.
    public static let dash: [Double] = [4, 3]
    public static func opacity(onDark: Bool) -> Double { onDark ? 0.30 : 0.32 }
}
