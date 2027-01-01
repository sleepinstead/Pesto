import Foundation

/// Help is shipped with the app and can be opened offline.
public enum HashHelp {
    public static func page(_ section: String) -> String {
        guard let file = Bundle.main.url(forResource: "Hash", withExtension: "html") else { return "chrome://version/" }
        return file.absoluteString + "#" + section
    }
}

public enum HelpMenuLinks {
    public struct Link: Equatable, Sendable {
        public let title: String
        public let url: String?
    }

    public static let all: [Link] = [
        Link(title: "Hash Help", url: HashHelp.page("start")),
        Link(title: "Tour of Hash", url: WelcomeTour.address(WelcomeTour.pages[0])),
        Link(title: "Release Notes", url: nil),
        Link(title: "Privacy", url: HashHelp.page("privacy")),
        Link(title: "Browser Version", url: "chrome://version/"),
        Link(title: "Open Source Licenses", url: "chrome://credits/")
    ]
}
