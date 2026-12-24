import Foundation

/// Help is shipped with the app and can be opened offline.
public enum PestoHelp {
    public static func page(_ section: String) -> String {
        guard let file = Bundle.main.url(forResource: "Pesto", withExtension: "html") else { return "chrome://version/" }
        return file.absoluteString + "#" + section
    }
}

public enum HelpMenuLinks {
    public struct Link: Equatable, Sendable {
        public let title: String
        public let url: String?
    }

    public static let all: [Link] = [
        Link(title: "Pesto Help", url: PestoHelp.page("start")),
        Link(title: "Tour of Pesto", url: WelcomeTour.address(WelcomeTour.pages[0])),
        Link(title: "Release Notes", url: nil),
        Link(title: "Privacy", url: PestoHelp.page("privacy")),
        Link(title: "Browser Version", url: "chrome://version/"),
        Link(title: "Open Source Licenses", url: "chrome://credits/")
    ]
}
