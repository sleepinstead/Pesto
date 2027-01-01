/// Dia's Focus Mode: the page alone. The sidebar and the toolbar go together, and each comes back over the page while the
/// pointer rests at its edge. It belongs to a window and isn't saved: the window's own sidebar and toolbar choices stay
/// as they were, so leaving it, or quitting in it, brings them back.
public enum FocusMode {
    /// Whether the sidebar is docked, from the window's own choice.
    public static func showsSidebar(chosen: Bool, focused: Bool) -> Bool { chosen && !focused }

    public static func menuTitle(focused: Bool) -> String { focused ? "Exit Focus Mode" : "Enter Focus Mode" }
}
