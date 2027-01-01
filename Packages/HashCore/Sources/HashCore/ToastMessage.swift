/// What a toast says: a picture, a few words, a quieter part after them and a key.
public struct ToastMessage: Equatable, Sendable {
    public enum Look: Equatable, Sendable {
        case glyph(LineGlyph)
        /// A small page.
        case screenshot
        /// A site's or an app's initial on a small tile.
        case letter(String)
        /// Hash's own icon.
        case hash
    }

    public var text: String
    /// Said more quietly: the space, the page, the site.
    public var after: String
    /// The key to press.
    public var key: String?
    public var look: Look

    public init(_ text: String, _ look: Look, after: String = "", key: String? = nil) {
        self.text = text
        self.look = look
        self.after = after
        self.key = key.map { $0 == "⎋" ? "esc" : $0 }
    }

    /// The words as VoiceOver and the log say them.
    public var spoken: String { [text, after, key ?? ""].filter { !$0.isEmpty }.joined(separator: " ") }

    /// How many seconds it stays: long enough to read, and longer where there is something to press.
    public func stays(hasButton: Bool) -> Double { hasButton || key != nil ? Self.pressTime : 2 }
    public static let pressTime = 3.5
    /// Once the pointer has left it.
    public static let afterPointer = 1.0

    public static let copiedURL = ToastMessage("Link copied", .glyph(.link))
    public static let copiedMarkdown = ToastMessage("Markdown link copied", .glyph(.markdown))
    public static let copiedQuote = ToastMessage("Quote copied", .glyph(.quote))
    public static func copiedLinks(_ count: Int) -> ToastMessage { count == 1 ? copiedURL : .init("\(count) links copied", .glyph(.links)) }
    public static let copiedFolder = ToastMessage("Folder link copied", .glyph(.folder))
    public static let copiedSplitView = ToastMessage("Split view link copied", .glyph(.splitView))
    public static let copiedDetails = ToastMessage("Details copied", .glyph(.copied))
    public static let copiedVersion = ToastMessage("Version copied", .glyph(.copied))

    public static let screenshotCopied = ToastMessage("Screenshot copied", .screenshot)
    public static func screenshotSaved(in folder: String) -> ToastMessage { .init("Saved to \(folder)", .screenshot) }
    public static let captureFailed = ToastMessage("Couldn’t take the screenshot", .glyph(.capture.crossed))
    public static let captureNotSaved = ToastMessage("Couldn’t save the screenshot", .glyph(.capture.crossed))
    /// A long page takes a moment.
    public static let capturing = ToastMessage("Taking the screenshot", .glyph(.capture))
    public static let noMessages = ToastMessage("Messages isn’t available", .glyph(.message.crossed))
    public static let pageSaved = ToastMessage("Page saved", .glyph(.pageSaved))
    public static let pageNotSaved = ToastMessage("Couldn’t save the page", .glyph(.page.crossed))

    public static let nothingToCast = ToastMessage("Play a video first", .glyph(.cast))
    public static let openPageFirst = ToastMessage("Open a page first", .glyph(.globe))
    public static let noArticle = ToastMessage("No article on this page", .glyph(.noArticle))
    public static let selectText = ToastMessage("Select some text first", .glyph(.textCursor))

    public static let cannotAddPane = ToastMessage("No room for another page", .glyph(.split.crossed))
    public static let lastPane = ToastMessage("The last page stays open", .glyph(.lastPage))
    /// The number of a message that is only that, "110%": its digits roll to the next one's.
    public var percent: Int? { text.hasSuffix("%") ? Int(text.dropLast()) : nil }
    /// The page's size, "110%". It changes in place while the user zooms.
    public static func zoom(_ level: String) -> ToastMessage { .init(level, .glyph(.zoom)) }

    public static func installed(_ name: String) -> ToastMessage { .init("\(name) installed", .letter(initial(name))) }
    public static func notInstalled(_ name: String) -> ToastMessage { .init("Couldn’t install \(name)", .glyph(.install.crossed)) }
    public static let cannotInstall = ToastMessage("This page can’t be installed", .glyph(.install.crossed))
    public static let onlyWebsitesInstall = ToastMessage("Only websites can be installed", .glyph(.install))
    public static func verificationCode(_ site: String) -> ToastMessage { .init("Code", .glyph(.key), after: "for \(site)") }

    /// The page kept the key: pressed once more, it is Hash's.
    public static func again(_ keys: String, _ text: String, _ look: Look) -> ToastMessage { .init(text, look, key: keys) }
    /// The first time a drag hides the sidebar.
    public static func sidebarKey(_ keys: String) -> ToastMessage { .init("Show the sidebar", .glyph(.sidebar), key: keys) }
    /// On the way into full screen.
    public static func exitFullScreen(_ keys: String) -> ToastMessage { .init("Leave full screen", .glyph(.leaveFullScreen), key: keys) }

    /// The letter a site, an app or a profile without a picture of its own shows.
    public static func initial(_ name: String) -> String {
        ((name.hasPrefix("www.") ? name.dropFirst(4) : name[...]).first { $0.isLetter || $0.isNumber }).map { String($0).uppercased() } ?? "?"
    }
}

extension ExclusiveAccessNotice.Toast {
    public var message: ToastMessage {
        switch self {
        case .exitFullscreen: .exitFullScreen("⎋")
        case .pointerHidden: .init("Show the pointer", .glyph(.pointer), key: "⎋")
        }
    }
}
