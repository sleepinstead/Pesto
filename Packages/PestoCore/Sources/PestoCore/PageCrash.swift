/// A page whose process ended under it. Chromium leaves the card blank then, and Chrome, like Dia, says so with a Reload button.
public enum PageCrash {
    public static let title = "Aw, Snap!"
    public static let button = "Reload"

    /// What the page says for an engine's process event (PestoEngine's setProcessEventHandler); nil for one that is no
    /// trouble: a tab put to sleep ("normal exit"), a slow page, a failed load.
    public static func message(kind: String, detail: String) -> String? {
        guard kind == "terminated" else { return nil }
        switch detail {
        case "crashed", "abnormal termination", "killed", "launch failed": return "Something went wrong while displaying this webpage."
        case "out of memory": return "Not enough memory to open this page. Close other tabs or apps, then reload."
        default: return nil
        }
    }
}
