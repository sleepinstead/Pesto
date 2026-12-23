import Foundation

/// Where the capture editor keeps the pictures added with its Image tool: a folder of their own per
/// drawing, in the temporary folder, removed when the editor closes (CaptureEditorView.discard).
@MainActor
enum EaselFiles {
    static func pictures(_ id: UUID) -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("Pesto Captures", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
