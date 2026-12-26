import Foundation

/// A dialog Chromium draws over a page (website sign-in, "Confirm Form Resubmission") or the window (Remove Extension), read
/// from its accessibility tree so Pesto can ask the same in its own design. Nil for anything but plain words, one or two
/// buttons, one tick box without fields and, for a sign-in, a name and a password: such a dialog keeps Chromium's look, as
/// there would be something Pesto doesn't show.
public struct EngineDialog: Equatable, Sendable {
    /// One element of the dialog, in reading order.
    public struct Element: Equatable, Sendable {
        public var role: String
        public var subrole: String?
        public var text: String
        public init(role: String, subrole: String? = nil, text: String = "") {
            self.role = role
            self.subrole = subrole
            self.text = text
        }
    }

    public let title: String
    public let message: String
    public let fields: [String]
    /// Chromium's last button is the one that goes ahead, the one before it says no.
    public let accept: String
    public let cancel: String?
    /// Where the buttons and fields are among the elements.
    public let acceptIndex: Int
    public let cancelIndex: Int?
    public let fieldIndices: [Int]
    /// "Report abuse" when an extension from the Web Store is removed.
    public let tick: String?
    public let tickIndex: Int?

    /// Among the dialogs about extensions, the one that removes: a title alone ("Remove “X”?"), where one that turns an
    /// extension on lists what it can do. Its words are in the engine's language, so they don't tell.
    public var removesExtension: Bool { fields.isEmpty && message.isEmpty && cancel != nil }

    /// A site's sign-in names the site in its title; Chromium says it in the message's first line.
    public var heading: (title: String, message: String) {
        guard !fields.isEmpty, let line = message.split(separator: "\n").first, let site = PageDialog.site(in: String(line)) else { return (title, message) }
        return ("\(title) to \(site)", String(message.dropFirst(line.count + 1)))
    }

    public init?(_ elements: [Element]) {
        var heading: String?, words: [String] = [], fields: [Int] = [], buttons: [Int] = [], ticks: [Int] = []
        for (index, element) in elements.enumerated() {
            switch element.role {
            case "AXGroup", "AXUnknown", "AXScrollArea": continue
            case "AXHeading": if heading == nil { heading = element.text } else { words.append(element.text) }
            case "AXStaticText": words.append(element.text)
            case "AXTextField": fields.append(index)
            case "AXCheckBox":
                guard !element.text.isEmpty else { return nil }
                ticks.append(index)
            case "AXButton":
                guard !element.text.isEmpty else { return nil }
                buttons.append(index)
            default: return nil
            }
        }
        guard let heading, !heading.isEmpty, let accept = buttons.last, buttons.count <= 2, ticks.isEmpty || ticks.count == 1 && fields.isEmpty else { return nil }
        let secure = fields.map { elements[$0].subrole == "AXSecureTextField" }
        guard fields.isEmpty || secure == [false, true] else { return nil }
        let labels = (fields + ticks).map { elements[$0].text }
        title = heading
        message = words.filter { !$0.isEmpty && !labels.contains($0) }.joined(separator: "\n")
        self.fields = fields.map { elements[$0].text }
        self.accept = elements[accept].text
        acceptIndex = accept
        cancelIndex = buttons.count == 2 ? buttons[0] : nil
        cancel = cancelIndex.map { elements[$0].text }
        fieldIndices = fields
        tickIndex = ticks.first
        tick = tickIndex.map { elements[$0].text }
    }
}
