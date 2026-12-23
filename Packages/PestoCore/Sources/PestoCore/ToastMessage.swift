/// What a toast says, and the tile in front of it: green for done, red for what didn't work, blue for what a click opens
/// or a button fills in, graphite for a key or a value.
public struct ToastMessage: Equatable, Sendable {
    public struct Look: Equatable, Sendable {
        /// An SF Symbol, or nil for Pesto's own icon.
        public let symbol: String?
        public let hue: PestoHue?
        init(_ symbol: String?, _ hue: PestoHue? = nil) {
            self.symbol = symbol
            self.hue = hue
        }

        public static let link = Look("link", .green)
        public static let copied = Look("doc.on.doc", .green)
        public static let screenshot = Look("camera.viewfinder", .green)
        public static let pin = Look("pin.fill", .green)
        public static let unpin = Look("pin.slash.fill")
        public static let pause = Look("pause.fill", .green)
        public static let saved = Look("doc.fill", .green)
        public static let installed = Look("arrow.down.app.fill", .green)
        public static let newTab = Look("plus.square.on.square", .blue)
        public static let restored = Look("arrow.uturn.backward", .blue)
        public static let archive = Look("archivebox.fill", .blue)
        public static let code = Look("key.fill", .blue)
        public static let pesto = Look(nil)
        public static let key = Look("command")
        public static let fullScreen = Look("arrow.up.left.and.arrow.down.right")
        public static let pointer = Look("cursorarrow")
        public static let sidebar = Look("sidebar.left")
        public static let zoom = Look("magnifyingglass")
    }

    public var text: String
    /// A key after the words, and the words after it.
    public var key: String?
    public var after: String
    public var look: Look

    public init(_ text: String, _ look: Look, key: String? = nil, after: String = "") {
        self.text = text
        self.look = look
        self.key = key.map { $0 == "⎋" ? "esc" : $0 }
        self.after = after
    }

    /// Something that didn't work, or can't be done here.
    public static func failed(_ text: String, _ symbol: String) -> ToastMessage { .init(text, Look(symbol, .red)) }
    /// Something to do first: nothing went wrong.
    public static func hint(_ text: String, _ symbol: String) -> ToastMessage { .init(text, Look(symbol)) }

    /// The words as VoiceOver and the log say them.
    public var spoken: String { [text, key ?? "", after].filter { !$0.isEmpty }.joined(separator: " ") }

    public static let copiedURL = ToastMessage("Copied Current URL", .link)
    public static let copiedMarkdown = ToastMessage("Copied URL as Markdown", .link)
    public static let copiedLinks = ToastMessage("Copied item links", .link)
    public static let screenshotCopied = ToastMessage("Screenshot Copied to Clipboard", .screenshot)
    public static let captureFailed = failed("Capture Failed", "camera.viewfinder")
    public static let cannotAddPane = failed("Cannot Add New Pane", "rectangle.split.2x1")
    public static let pageNotSaved = failed("Couldn’t Save the Page", "doc.fill")
    public static let nothingToCast = hint("Nothing to Cast", "airplayvideo")
    public static let openPageFirst = hint("Open a Page First", "globe")
    public static let verificationCode = ToastMessage("Verification code", .code)

    /// "[esc] again to exit full screen", "[⌘S] again to Hide Sidebar".
    public static func again(_ keys: String, _ after: String, _ look: Look) -> ToastMessage { .init("", look, key: keys, after: after) }
    /// The first time a drag hides the sidebar.
    public static func sidebarKey(_ keys: String) -> ToastMessage { .init("Show or hide the sidebar with", .sidebar, key: keys) }
    /// On the way into full screen.
    public static func exitFullScreen(_ keys: String) -> ToastMessage { .init("To exit full screen, press", .fullScreen, key: keys) }
}

extension ExclusiveAccessNotice.Toast {
    public var message: ToastMessage {
        switch self {
        case .exitFullscreen: .exitFullScreen("⎋")
        case .pointerHidden: .init("Your cursor is hidden. Press", .pointer, key: "⎋", after: "to show it")
        }
    }
}

/// What a toast does when another message takes its place.
public enum ToastChange: Equatable, Sendable {
    /// Rises from the window's edge: nothing was up, or something about another thing.
    case rise
    /// The same words again: a small hop says it happened again.
    case hop
    /// The same thing with other words (a zoom level): changes where it is.
    case inPlace

    public static func from(_ old: ToastMessage?, to new: ToastMessage) -> ToastChange {
        guard let old, old.look == new.look else { return .rise }
        return old == new ? .hop : .inPlace
    }
}
