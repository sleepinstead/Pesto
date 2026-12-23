import Foundation

/// The SF Symbol beside a permission on the install sheet. Chromium hands over its sentence only, in the browser's
/// language, so this reads English words and falls back to a tick.
public enum ExtensionPermissionSymbol {
    private static let words: [(String, String)] = [
        ("password", "key"), ("download", "arrow.down.to.line"), ("bookmark", "bookmark"), ("history", "clock"), ("notification", "bell"),
        ("location", "location"), ("clipboard", "doc.on.clipboard"), ("copy and paste", "doc.on.clipboard"), ("microphone", "mic"), ("camera", "video"),
        ("debugger", "ladybug"), ("extensions", "puzzlepiece.extension"), ("privacy", "hand.raised"), ("tab", "square.on.square"),
        ("native app", "macwindow"), ("proxy", "network"), ("capture", "camera.viewfinder"), ("website", "globe"), ("site", "globe"), ("web page", "globe"), ("data on", "globe")
    ]

    public static func name(for line: String) -> String {
        let line = line.lowercased()
        return words.first { line.contains($0.0) }?.1 ?? "checkmark"
    }
}
